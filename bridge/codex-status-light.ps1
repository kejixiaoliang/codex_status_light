param(
  <# 默认读取 bridge/config.json；如果不存在，会退回 config.example.json。 #>
  [string]$ConfigPath = (Join-Path $PSScriptRoot "config.json"),

  <# 也可以通过命令行覆盖配置，例如 -PortName COM5。 #>
  [string]$PortName,
  [int]$BaudRate,
  [string]$ListenPrefix
)

$ErrorActionPreference = "Stop"

function Read-Config {
  param([string]$Path)

  <# 正常使用时建议复制 config.example.json 为 config.json；这里保留 fallback，方便第一次运行。 #>
  $fallbackPath = Join-Path $PSScriptRoot "config.example.json"
  if (Test-Path -LiteralPath $Path) {
    return Get-Content -Raw -LiteralPath $Path | ConvertFrom-Json
  }

  Write-Warning "Config file not found: $Path. Using config.example.json. Copy it to config.json and set your COM port."
  return Get-Content -Raw -LiteralPath $fallbackPath | ConvertFrom-Json
}

function Write-JsonResponse {
  param(
    [System.Net.HttpListenerContext]$Context,
    [int]$StatusCode,
    [hashtable]$Body
  )

  <# 所有 HTTP 响应统一返回 JSON，方便浏览器、Invoke-RestMethod 或其他脚本调用。 #>
  $json = $Body | ConvertTo-Json -Compress
  $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
  $Context.Response.StatusCode = $StatusCode
  $Context.Response.ContentType = "application/json; charset=utf-8"
  $Context.Response.ContentLength64 = $bytes.Length
  $Context.Response.OutputStream.Write($bytes, 0, $bytes.Length)
  $Context.Response.OutputStream.Close()
}

function Send-SerialLine {
  param(
    [System.IO.Ports.SerialPort]$SerialPort,
    [string]$Line
  )

  <# 如果串口被断开后重新调用接口，这里会尝试重新打开。 #>
  if (-not $SerialPort.IsOpen) {
    $SerialPort.Open()
    Start-Sleep -Milliseconds 300
  }

  $SerialPort.WriteLine($Line)
}

function Normalize-State {
  param([string]$Value)

  <# HTTP 接口使用小写路径，发给 ESP32 的串口命令统一使用大写状态名。 #>
  switch ($Value.ToLowerInvariant()) {
    "running" { return "RUNNING" }
    "done" { return "DONE" }
    "waiting" { return "WAITING" }
    default { return $null }
  }
}

$config = Read-Config -Path $ConfigPath

<# 命令行参数优先，其次读取 config.json，最后使用脚本默认值。 #>
if (-not $PortName) {
  $PortName = [string]$config.portName
}
if (-not $BaudRate) {
  $BaudRate = [int]$config.baudRate
}
if (-not $ListenPrefix) {
  $ListenPrefix = [string]$config.listenPrefix
}

if (-not $PortName) {
  throw "Missing portName. Set it in bridge/config.json or pass -PortName COM5."
}
if (-not $BaudRate) {
  $BaudRate = 115200
}
if (-not $ListenPrefix) {
  $ListenPrefix = "http://127.0.0.1:8765/"
}
if (-not $ListenPrefix.EndsWith("/")) {
  <# HttpListener 的 prefix 必须以 / 结尾。 #>
  $ListenPrefix = "$ListenPrefix/"
}

<# SerialPort 只负责把本地 HTTP 状态转换成 ESP32 能识别的一行文本命令。 #>
$serial = [System.IO.Ports.SerialPort]::new($PortName, $BaudRate, [System.IO.Ports.Parity]::None, 8, [System.IO.Ports.StopBits]::One)
$serial.NewLine = "`n"
$serial.ReadTimeout = 250
$serial.WriteTimeout = 1000

$listener = [System.Net.HttpListener]::new()
$listener.Prefixes.Add($ListenPrefix)

try {
  <# 启动时先打开串口并设置默认亮度，让硬件进入可控状态。 #>
  try {
    $serial.Open()
  } catch [System.UnauthorizedAccessException] {
    Write-Host ""
    Write-Host "无法打开串口 $PortName：访问被拒绝。" -ForegroundColor Red
    Write-Host "常见原因：" -ForegroundColor Yellow
    Write-Host "1. Arduino IDE 串口监视器正在占用这个 COM 口。"
    Write-Host "2. 另一个 codex-status-light.ps1 桥接窗口还在运行。"
    Write-Host "3. 其他串口工具正在连接 ESP32-S3。"
    Write-Host "4. config.json 里的 portName 不是当前 ESP32-S3 的真实端口。"
    Write-Host ""
    Write-Host "建议操作：" -ForegroundColor Yellow
    Write-Host "- 关闭 Arduino 串口监视器。"
    Write-Host "- 关闭旧的桥接 PowerShell 窗口，或 Ctrl+C 停止它。"
    Write-Host "- 拔插 ESP32-S3 后重新查看 COM 口。"
    Write-Host "- 运行：[System.IO.Ports.SerialPort]::GetPortNames()"
    throw
  }
  Start-Sleep -Milliseconds 300
  if ($config.defaultBrightness) {
    Send-SerialLine -SerialPort $serial -Line "BRIGHTNESS $([int]$config.defaultBrightness)"
  }

  $listener.Start()
  Write-Host "Codex Status Light bridge listening on $ListenPrefix"
  Write-Host "Serial: $PortName @ $BaudRate"
  Write-Host "Endpoints: /state/running /state/done /state/waiting /clear /brightness?value=48"
  Write-Host "Press Ctrl+C to stop."

  while ($listener.IsListening) {
    <# GetContext 是阻塞调用：没有 HTTP 请求时脚本就在这里等待。 #>
    $context = $listener.GetContext()
    $path = $context.Request.Url.AbsolutePath.Trim("/")
    $method = $context.Request.HttpMethod

    try {
      if ($method -ne "GET") {
        <# 第一版只做简单状态触发，所以只开放 GET，浏览器地址栏也能直接测试。 #>
        Write-JsonResponse -Context $context -StatusCode 405 -Body @{
          ok = $false
          error = "METHOD_NOT_ALLOWED"
        }
        continue
      }

      if ($path -eq "" -or $path -eq "status") {
        <# 浏览器打开根地址时返回使用说明，避免误以为桥接程序出错。 #>
        Write-JsonResponse -Context $context -StatusCode 200 -Body @{
          ok = $true
          service = "codex-status-light"
          serial = @{
            portName = $PortName
            baudRate = $BaudRate
            isOpen = $serial.IsOpen
          }
          endpoints = @("/state/running", "/state/done", "/state/waiting", "/clear", "/brightness?value=48", "/status")
        }
        continue
      }

      if ($path -match "^state/(running|done|waiting)$") {
        <# /state/running -> STATE RUNNING #>
        $state = Normalize-State -Value $Matches[1]
        Send-SerialLine -SerialPort $serial -Line "STATE $state"
        Write-JsonResponse -Context $context -StatusCode 200 -Body @{
          ok = $true
          state = $state
        }
        continue
      }

      if ($path -eq "clear") {
        <# 清空灯板，主要用于调试或临时关闭显示。 #>
        Send-SerialLine -SerialPort $serial -Line "CLEAR"
        Write-JsonResponse -Context $context -StatusCode 200 -Body @{
          ok = $true
          action = "CLEAR"
        }
        continue
      }

      if ($path -eq "brightness") {
        <# 亮度值会夹在 1..160，和固件里的保护范围保持一致。 #>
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
        Send-SerialLine -SerialPort $serial -Line "BRIGHTNESS $value"
        Write-JsonResponse -Context $context -StatusCode 200 -Body @{
          ok = $true
          brightness = $value
        }
        continue
      }

      <# 未识别路径返回可用接口列表，方便手动测试时发现拼写问题。 #>
      Write-JsonResponse -Context $context -StatusCode 404 -Body @{
        ok = $false
        error = "NOT_FOUND"
        endpoints = @("/state/running", "/state/done", "/state/waiting", "/clear", "/brightness?value=48")
      }
    } catch {
      <# 串口断开、COM 口被占用、写入超时等错误会走到这里。 #>
      Write-JsonResponse -Context $context -StatusCode 500 -Body @{
        ok = $false
        error = "BRIDGE_ERROR"
        message = $_.Exception.Message
      }
    }
  }
} finally {
  <# 无论正常退出还是 Ctrl+C，都尽量释放 HTTP listener 和串口。 #>
  if ($listener.IsListening) {
    $listener.Stop()
  }
  $listener.Close()

  if ($serial.IsOpen) {
    $serial.Close()
  }
  $serial.Dispose()
}
