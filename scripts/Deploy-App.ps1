#Requires -RunAsAdministrator
<#
.SYNOPSIS
  Deploys frontend to IIS and backend Node API from a release folder.
#>
param(
  [string]$ReleaseDir = "C:\Temp\TaskManagerDeploy",
  [string]$SiteName = "TaskManager",
  [string]$SitePath = "C:\inetpub\wwwroot\TaskManager",
  [string]$ApiPath = "C:\apps\TaskManagerApi",
  [int]$ApiPort = 3000
)

$ErrorActionPreference = "Stop"

$frontendSrc = Join-Path $ReleaseDir "frontend"
$backendSrc = Join-Path $ReleaseDir "backend"

if (-not (Test-Path $frontendSrc)) { throw "Missing frontend release at $frontendSrc" }
if (-not (Test-Path $backendSrc)) { throw "Missing backend release at $backendSrc" }

Write-Host "==> Deploying frontend to $SitePath"
New-Item -ItemType Directory -Force -Path $SitePath | Out-Null
Get-ChildItem -Path $SitePath -Force | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
Copy-Item -Path (Join-Path $frontendSrc "*") -Destination $SitePath -Recurse -Force

Import-Module WebAdministration -ErrorAction SilentlyContinue
if (Get-Command Restart-WebAppPool -ErrorAction SilentlyContinue) {
  Restart-WebAppPool -Name $SiteName -ErrorAction SilentlyContinue
}

Write-Host "==> Deploying backend to $ApiPath"
New-Item -ItemType Directory -Force -Path $ApiPath | Out-Null
robocopy $backendSrc $ApiPath /MIR /NFL /NDL /NJH /NJS /nc /ns /np | Out-Null
if ($LASTEXITCODE -ge 8) { throw "Backend copy failed with robocopy code $LASTEXITCODE" }

Push-Location $ApiPath
try {
  npm install --omit=dev
} finally {
  Pop-Location
}

Write-Host "==> Restarting Node API on port $ApiPort"
Get-CimInstance Win32_Process -Filter "Name = 'node.exe'" | Where-Object {
  $_.CommandLine -match [regex]::Escape($ApiPath) -or $_.CommandLine -match "server\.js"
} | ForEach-Object {
  Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
}

Start-Sleep -Seconds 1

$env:PORT = "$ApiPort"
$startInfo = New-Object System.Diagnostics.ProcessStartInfo
$startInfo.FileName = "node"
$startInfo.Arguments = "server.js"
$startInfo.WorkingDirectory = $ApiPath
$startInfo.UseShellExecute = $false
$startInfo.CreateNoWindow = $true
$startInfo.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
[System.Diagnostics.Process]::Start($startInfo) | Out-Null

Start-Sleep -Seconds 2
try {
  $health = Invoke-RestMethod -Uri "http://127.0.0.1:$ApiPort/api/health" -TimeoutSec 5
  Write-Host ("API healthy: " + ($health | ConvertTo-Json -Compress))
} catch {
  Write-Warning "API did not respond yet on port $ApiPort. Check Node is installed and server.js starts."
}

Write-Host "Deploy finished."
