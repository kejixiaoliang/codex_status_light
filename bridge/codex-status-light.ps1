param(
  [string]$ConfigPath = (Join-Path $PSScriptRoot "config.json"),
  [string]$PortName,
  [int]$BaudRate,
  [string]$ListenPrefix
)

$ErrorActionPreference = "Stop"

$script:SerialPort = $null
$script:CurrentPortName = $null
$script:LastState = "DONE"
$script:BridgeStartedAt = Get-Date

function Read-Config {
  param([string]$Path)

  $fallbackPath = Join-Path $PSScriptRoot "config.example.json"
  if (Test-Path -LiteralPath $Path) {
    return Get-Content -Raw -LiteralPath $Path | ConvertFrom-Json
  }

  Write-Warning "Config file not found: $Path. Using config.example.json."
  return Get-Content -Raw -LiteralPath $fallbackPath | ConvertFrom-Json
}

function Write-JsonResponse {
  param(
    [System.Net.HttpListenerContext]$Context,
    [int]$StatusCode,
    [hashtable]$Body
  )

  $json = $Body | ConvertTo-Json -Compress
  $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
  $Context.Response.StatusCode = $StatusCode
  $Context.Response.ContentType = "application/json; charset=utf-8"
  $Context.Response.ContentLength64 = $bytes.Length
  $Context.Response.OutputStream.Write($bytes, 0, $bytes.Length)
  $Context.Response.OutputStream.Close()
}

function Close-Serial {
  if ($script:SerialPort) {
    try {
      if ($script:SerialPort.IsOpen) {
        $script:SerialPort.Close()
      }
    } catch {
    }
    try {
      $script:SerialPort.Dispose()
    } catch {
    }
  }

  $script:SerialPort = $null
  $script:CurrentPortName = $null
}

function New-SerialPort {
  param([string]$Name)

  $port = [System.IO.Ports.SerialPort]::new(
    $Name,
    $BaudRate,
    [System.IO.Ports.Parity]::None,
    8,
    [System.IO.Ports.StopBits]::One
  )
  $port.NewLine = "`n"
  $port.ReadTimeout = 450
  $port.WriteTimeout = 1000
  return $port
}

function Test-CodexStatusLightPort {
  param([string]$Name)

  $probe = $null
  try {
    $probe = New-SerialPort -Name $Name
    $probe.Open()
    Start-Sleep -Milliseconds 900
    $probe.DiscardInBuffer()
    $probe.WriteLine("PING")

    $deadline = (Get-Date).AddMilliseconds(1600)
    while ((Get-Date) -lt $deadline) {
      try {
        $line = $probe.ReadLine().Trim()
        if ($line -eq "PONG CODEX_STATUS_LIGHT" -or $line -eq "READY CODEX_STATUS_LIGHT") {
          return $true
        }
      } catch [System.TimeoutException] {
      }
    }
  } catch {
    return $false
  } finally {
    if ($probe) {
      try {
        if ($probe.IsOpen) {
          $probe.Close()
        }
      } catch {
      }
      try {
        $probe.Dispose()
      } catch {
      }
    }
  }

  return $false
}

function Find-CodexStatusLightPort {
  $ports = [System.IO.Ports.SerialPort]::GetPortNames() | Sort-Object
  foreach ($candidate in $ports) {
    Write-Host "Probing $candidate ..."
    if (Test-CodexStatusLightPort -Name $candidate) {
      return $candidate
    }
  }
  return $null
}

function Connect-Serial {
  param([bool]$ForceDiscover = $false)

  if ($script:SerialPort -and $script:SerialPort.IsOpen -and -not $ForceDiscover) {
    return
  }

  Close-Serial

  $configuredPort = [string]$PortName
  if ([string]::IsNullOrWhiteSpace($configuredPort) -or $configuredPort.ToLowerInvariant() -eq "auto" -or $ForceDiscover) {
    Write-Host "Searching for Codex Status Light serial port ..."
    $configuredPort = Find-CodexStatusLightPort
    if (-not $configuredPort) {
      throw "No Codex Status Light device found. Make sure the ESP32-S3 is plugged in and firmware with PING support is flashed."
    }
  }

  $script:SerialPort = New-SerialPort -Name $configuredPort
  $script:SerialPort.Open()
  Start-Sleep -Milliseconds 300
  $script:CurrentPortName = $configuredPort
  Write-Host "Connected serial: $script:CurrentPortName @ $BaudRate"
}

function Send-SerialLine {
  param([string]$Line)

  try {
    Connect-Serial
    $script:SerialPort.WriteLine($Line)
  } catch {
    Write-Warning "Serial write failed. Reconnecting and retrying once. $($_.Exception.Message)"
    Close-Serial
    Connect-Serial -ForceDiscover $true
    $script:SerialPort.WriteLine($Line)
  }
}

function Normalize-State {
  param([string]$Value)

  switch ($Value.ToLowerInvariant()) {
    "running" { return "RUNNING" }
    "done" { return "DONE" }
    "waiting" { return "WAITING" }
    default { return $null }
  }
}

$config = Read-Config -Path $ConfigPath

if (-not $PortName) {
  $PortName = [string]$config.portName
}
if (-not $BaudRate) {
  $BaudRate = [int]$config.baudRate
}
if (-not $ListenPrefix) {
  $ListenPrefix = [string]$config.listenPrefix
}

if (-not $BaudRate) {
  $BaudRate = 115200
}
if (-not $ListenPrefix) {
  $ListenPrefix = "http://127.0.0.1:8765/"
}
if (-not $ListenPrefix.EndsWith("/")) {
  $ListenPrefix = "$ListenPrefix/"
}

$listener = [System.Net.HttpListener]::new()
$listener.Prefixes.Add($ListenPrefix)

try {
  Connect-Serial
  if ($config.defaultBrightness) {
    Send-SerialLine -Line "BRIGHTNESS $([int]$config.defaultBrightness)"
  }
  Send-SerialLine -Line "STATE $script:LastState"

  $listener.Start()
  Write-Host "Codex Status Light bridge listening on $ListenPrefix"
  Write-Host "Endpoints: /state/running /state/done /state/waiting /clear /brightness?value=48 /status"
  Write-Host "Press Ctrl+C to stop."

  while ($listener.IsListening) {
    $context = $listener.GetContext()
    $path = $context.Request.Url.AbsolutePath.Trim("/")
    $method = $context.Request.HttpMethod

    try {
      if ($method -ne "GET") {
        Write-JsonResponse -Context $context -StatusCode 405 -Body @{
          ok = $false
          error = "METHOD_NOT_ALLOWED"
        }
        continue
      }

      if ($path -eq "" -or $path -eq "status") {
        Write-JsonResponse -Context $context -StatusCode 200 -Body @{
          ok = $true
          service = "codex-status-light"
          startedAt = $script:BridgeStartedAt.ToString("s")
          lastState = $script:LastState
          serial = @{
            portName = $script:CurrentPortName
            baudRate = $BaudRate
            isOpen = [bool]($script:SerialPort -and $script:SerialPort.IsOpen)
            configuredPort = $PortName
          }
          endpoints = @("/state/running", "/state/done", "/state/waiting", "/clear", "/brightness?value=48", "/status")
        }
        continue
      }

      if ($path -match "^state/(running|done|waiting)$") {
        $state = Normalize-State -Value $Matches[1]
        Send-SerialLine -Line "STATE $state"
        $script:LastState = $state
        Write-JsonResponse -Context $context -StatusCode 200 -Body @{
          ok = $true
          state = $state
          portName = $script:CurrentPortName
        }
        continue
      }

      if ($path -eq "clear") {
        Send-SerialLine -Line "CLEAR"
        $script:LastState = "CLEAR"
        Write-JsonResponse -Context $context -StatusCode 200 -Body @{
          ok = $true
          action = "CLEAR"
          portName = $script:CurrentPortName
        }
        continue
      }

      if ($path -eq "brightness") {
        $rawValue = $context.Request.QueryString["value"]
        $value = 0
        if (-not [int]::TryParse($rawValue, [ref]$value)) {
          Write-JsonResponse -Context $context -StatusCode 400 -Body @{
            ok = $false
            error = "INVALID_BRIGHTNESS"
            message = "Use /brightness?value=48 with a value from 1 to 160."
          }
          continue
        }

        $value = [Math]::Max(1, [Math]::Min(160, $value))
        Send-SerialLine -Line "BRIGHTNESS $value"
        Write-JsonResponse -Context $context -StatusCode 200 -Body @{
          ok = $true
          brightness = $value
          portName = $script:CurrentPortName
        }
        continue
      }

      Write-JsonResponse -Context $context -StatusCode 404 -Body @{
        ok = $false
        error = "NOT_FOUND"
        endpoints = @("/state/running", "/state/done", "/state/waiting", "/clear", "/brightness?value=48", "/status")
      }
    } catch {
      Write-JsonResponse -Context $context -StatusCode 500 -Body @{
        ok = $false
        error = "BRIDGE_ERROR"
        message = $_.Exception.Message
        portName = $script:CurrentPortName
      }
    }
  }
} finally {
  if ($listener.IsListening) {
    $listener.Stop()
  }
  $listener.Close()
  Close-Serial
}
