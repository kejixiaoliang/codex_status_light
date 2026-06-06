param(
  [Parameter(Mandatory = $true)]
  [ValidateSet("running", "done", "waiting")]
  [string]$State,

  [string]$BaseUrl = "http://127.0.0.1:8765",

  [int]$TimeoutSec = 3,

  [string]$LogPath = (Join-Path $env:TEMP "codex-status-light-hook.log")
)

$ErrorActionPreference = "Stop"

function Write-HookLog {
  param([string]$Message)

  $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
  Add-Content -LiteralPath $LogPath -Encoding UTF8 -Value "[$timestamp] $Message"
}

try {
  <# Codex 会把 hook 事件 JSON 通过 stdin 传进来；当前版本只需要触发灯光状态，所以读掉但不解析。 #>
  $null = [Console]::In.ReadToEnd()

  $normalizedBaseUrl = $BaseUrl.TrimEnd("/")
  $statePath = $State.ToLowerInvariant()
  $uri = "$normalizedBaseUrl/state/$statePath"

  <# hooks 不直接碰串口，只调用本地桥接 HTTP 接口。桥接未启动时不影响 Codex 正常运行。 #>
  Invoke-RestMethod -Method Get -Uri $uri -TimeoutSec $TimeoutSec | Out-Null
  Write-HookLog "state=$State ok uri=$uri"
  exit 0
} catch {
  <# 状态灯是辅助显示，失败时只写日志，不阻塞 Codex 的正常工作流。 #>
  try {
    Write-HookLog "state=$State error=$($_.Exception.Message)"
  } catch {
  }
  exit 0
}
