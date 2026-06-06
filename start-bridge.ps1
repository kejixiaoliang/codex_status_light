param(
  [string]$PortName
)

$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$BridgeScript = Join-Path $ProjectRoot "bridge\codex-status-light.ps1"
$ConfigPath = Join-Path $ProjectRoot "bridge\config.json"
$ExampleConfigPath = Join-Path $ProjectRoot "bridge\config.example.json"

if (-not (Test-Path -LiteralPath $ConfigPath)) {
  Copy-Item -LiteralPath $ExampleConfigPath -Destination $ConfigPath
  Write-Host "Created bridge\config.json from config.example.json."
  Write-Host "Please edit bridge\config.json and set portName to your ESP32-S3 COM port."
  Write-Host ""
}

Write-Host "Visible serial ports:"
[System.IO.Ports.SerialPort]::GetPortNames() | ForEach-Object {
  Write-Host "  $_"
}
Write-Host ""

if ($PortName) {
  & $BridgeScript -ConfigPath $ConfigPath -PortName $PortName
} else {
  & $BridgeScript -ConfigPath $ConfigPath
}
