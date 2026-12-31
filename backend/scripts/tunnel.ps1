# Opens a free Cloudflare quick tunnel to the MCP server, then restarts the API and the public MCP
# listener so both know the new address. The address changes on every run.
#
#   powershell -File scripts\tunnel.ps1
$ErrorActionPreference = "Stop"
$cloudflared = "D:\tools\cloudflared\cloudflared.exe"
$backend = Split-Path $PSScriptRoot -Parent
$logs = "$env:USERPROFILE\.memora\logs"
New-Item -ItemType Directory -Force $logs | Out-Null

function Stop-Port($port) {
  $c = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($c) { Stop-Process -Id $c.OwningProcess -Force }
}

$url = $null
foreach ($try in 1..4) {
  Get-Process cloudflared -ErrorAction SilentlyContinue | Stop-Process -Force
  Remove-Item "$logs\tunnel.err.log" -ErrorAction SilentlyContinue
  Start-Process $cloudflared -ArgumentList "tunnel", "--no-autoupdate", "--url", "http://127.0.0.1:8001" `
    -WindowStyle Hidden -RedirectStandardOutput "$logs\tunnel.out.log" -RedirectStandardError "$logs\tunnel.err.log"
  $found = $null
  foreach ($i in 1..20) {
    Start-Sleep -Seconds 2
    $m = Select-String -Path "$logs\tunnel.err.log" -Pattern 'https://[a-z0-9-]+\.trycloudflare\.com' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($m) { $found = $m.Matches[0].Value; break }
  }
  if (-not $found) { continue }
  # A new name can take a while to appear, and sometimes never does: then ask for another.
  foreach ($i in 1..18) {
    if (Resolve-DnsName ([uri]$found).Host -Server 1.1.1.1 -Type A -ErrorAction SilentlyContinue) { $url = $found; break }
    Start-Sleep -Seconds 5
  }
  if ($url) { break }
  Write-Output "attempt ${try}: $found never appeared, asking for another address"
}
if (-not $url) { throw "No working tunnel address after 4 attempts." }

Stop-Port 8000; Stop-Port 8001
$env:MEMORA_PUBLIC_URL = $url
foreach ($name in "api", "mcp-public") {
  Start-Process uv -ArgumentList "run", "memora", $name -WorkingDirectory $backend -WindowStyle Hidden `
    -RedirectStandardOutput "$logs\$name.out.log" -RedirectStandardError "$logs\$name.err.log"
}
$url | Set-Content "$env:USERPROFILE\.memora\public-url.txt" -Encoding ascii
Write-Output "Connector address for Claude: $url/mcp"
