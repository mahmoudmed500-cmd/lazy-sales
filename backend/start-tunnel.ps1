# Starts the lazy backend and a free Cloudflare quick tunnel on Windows.
# Double-click the "lazy server" desktop shortcut to run this.
$ErrorActionPreference = 'Stop'

$backendDir = $PSScriptRoot
$dataDir = Join-Path $env:LOCALAPPDATA 'lazy'
New-Item -ItemType Directory -Force -Path $dataDir | Out-Null

$port = 8000
$urlFile = Join-Path $dataDir 'public-url.txt'
$cf = Join-Path $dataDir 'cloudflared.exe'

$listening = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
if (-not $listening) {
    $python = Join-Path $backendDir '.venv\Scripts\python.exe'
    if (-not (Test-Path $python)) {
        throw "Python venv not found at $python. Create it and run: pip install -r requirements.txt"
    }
    $backend = Start-Process -FilePath $python `
        -ArgumentList '-m', 'uvicorn', 'main:app', '--host', '127.0.0.1', '--port', "$port" `
        -WorkingDirectory $backendDir -PassThru -WindowStyle Hidden `
        -RedirectStandardOutput (Join-Path $dataDir 'backend.out.log') `
        -RedirectStandardError (Join-Path $dataDir 'backend.err.log')
    $backend.Id | Set-Content (Join-Path $dataDir 'backend.pid')
    Write-Host "Started backend (PID $($backend.Id))."
    Start-Sleep -Seconds 6
} else {
    Write-Host "Backend already listening on port $port."
}

if (-not (Test-Path $cf)) {
    Write-Host 'Downloading cloudflared...'
    Invoke-WebRequest `
        -Uri 'https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-windows-amd64.exe' `
        -OutFile $cf -UseBasicParsing
}

$tunnelPidFile = Join-Path $dataDir 'tunnel.pid'
$existing = $null
if (Test-Path $tunnelPidFile) {
    $existing = Get-Process -Id (Get-Content $tunnelPidFile) -ErrorAction SilentlyContinue
}
if (-not $existing) {
    $tunnel = Start-Process -FilePath $cf `
        -ArgumentList 'tunnel', '--url', "http://127.0.0.1:$port", '--no-autoupdate' `
        -PassThru -WindowStyle Hidden `
        -RedirectStandardOutput (Join-Path $dataDir 'tunnel.out.log') `
        -RedirectStandardError (Join-Path $dataDir 'tunnel.err.log')
    $tunnel.Id | Set-Content $tunnelPidFile
    Write-Host "Started tunnel (PID $($tunnel.Id))."
    Start-Sleep -Seconds 15
}

$log = Join-Path $dataDir 'tunnel.err.log'
$url = Get-Content $log -ErrorAction SilentlyContinue |
    Select-String -Pattern 'https://[a-z0-9-]+\.trycloudflare\.com' -AllMatches |
    ForEach-Object { $_.Matches.Value } |
    Select-Object -Last 1

if (-not $url) {
    throw "Tunnel URL not found yet. Check $log"
}

$url | Set-Content $urlFile
Write-Host ''
Write-Host "Backend URL: $url"
Write-Host 'Enter this URL in the lazy app setup screen.'
Write-Host 'Shop PIN: the SHOP_PIN value in backend\.env'
Write-Host ''
Write-Host 'Keep this PC awake while the phone uses the app.'
Write-Host 'If the tunnel restarts, the URL changes. Enter the new one in the app settings.'
