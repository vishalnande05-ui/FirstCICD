<#
.SYNOPSIS
  Deploys frontend to IIS site path and backend Node API from a release folder.
#>
param(
  [string]$ReleaseDir = "C:\Temp\TaskManagerDeploy",
  [string]$SiteName = "VgnCICD",
  [string]$SitePath = "C:\inetpub\wwwroot\TaskManager",
  [string]$ApiPath = "C:\apps\TaskManagerApi",
  [int]$ApiPort = 3000
)

$ErrorActionPreference = "Stop"

$frontendSrc = Join-Path $ReleaseDir "frontend"
$backendSrc = Join-Path $ReleaseDir "backend"

if (-not (Test-Path $frontendSrc)) { throw "Missing frontend release at $frontendSrc" }
if (-not (Test-Path $backendSrc)) { throw "Missing backend release at $backendSrc" }

$frontendFiles = Get-ChildItem -Path $frontendSrc -Recurse -File -ErrorAction SilentlyContinue
if (-not $frontendFiles -or $frontendFiles.Count -lt 1) {
  throw "Frontend folder is empty: $frontendSrc"
}

Write-Host "==> Deploying frontend ($($frontendFiles.Count) files) to $SitePath"
New-Item -ItemType Directory -Force -Path $SitePath | Out-Null

# robocopy is more reliable than Copy-Item wildcards on Windows/IIS paths
$rc = Start-Process -FilePath "robocopy.exe" -ArgumentList @(
  $frontendSrc, $SitePath, "/E", "/PURGE", "/NFL", "/NDL", "/NJH", "/NJS", "/NC", "/NS", "/NP"
) -Wait -PassThru -NoNewWindow
# robocopy exit codes 0-7 are success
if ($rc.ExitCode -ge 8) {
  throw "Frontend robocopy failed with code $($rc.ExitCode)"
}

$deployed = Get-ChildItem -Path $SitePath -Recurse -File -ErrorAction SilentlyContinue
if (-not $deployed -or $deployed.Count -lt 1) {
  throw "IIS folder is still empty after copy: $SitePath"
}
Write-Host "==> IIS folder now has $($deployed.Count) files"
$deployed | Select-Object -First 15 FullName | ForEach-Object { Write-Host $_.FullName }

Import-Module WebAdministration -ErrorAction SilentlyContinue
if (Get-Command Restart-WebAppPool -ErrorAction SilentlyContinue) {
  Restart-WebAppPool -Name $SiteName -ErrorAction SilentlyContinue
}
if (Get-Command Start-Website -ErrorAction SilentlyContinue) {
  Start-Website -Name $SiteName -ErrorAction SilentlyContinue
}

Write-Host "==> Deploying backend to $ApiPath"
New-Item -ItemType Directory -Force -Path $ApiPath | Out-Null
$rc2 = Start-Process -FilePath "robocopy.exe" -ArgumentList @(
  $backendSrc, $ApiPath, "/E", "/PURGE", "/NFL", "/NDL", "/NJH", "/NJS", "/NC", "/NS", "/NP"
) -Wait -PassThru -NoNewWindow
if ($rc2.ExitCode -ge 8) {
  throw "Backend robocopy failed with code $($rc2.ExitCode)"
}

Push-Location $ApiPath
try {
  if (Get-Command npm -ErrorAction SilentlyContinue) {
    npm install --omit=dev
  } else {
    Write-Warning "npm not found on PATH for this account. Install Node.js LTS on the server."
  }
} finally {
  Pop-Location
}

Write-Host "==> Restarting Node API on port $ApiPort"
Get-CimInstance Win32_Process -Filter "Name = 'node.exe'" -ErrorAction SilentlyContinue | Where-Object {
  $_.CommandLine -and ($_.CommandLine -match [regex]::Escape($ApiPath) -or $_.CommandLine -match "server\.js")
} | ForEach-Object {
  Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
}

Start-Sleep -Seconds 1

if (Get-Command node -ErrorAction SilentlyContinue) {
  $env:PORT = "$ApiPort"
  $startInfo = New-Object System.Diagnostics.ProcessStartInfo
  $startInfo.FileName = "node"
  $startInfo.Arguments = "server.js"
  $startInfo.WorkingDirectory = $ApiPath
  $startInfo.UseShellExecute = $false
  $startInfo.CreateNoWindow = $true
  [System.Diagnostics.Process]::Start($startInfo) | Out-Null
  Start-Sleep -Seconds 2
  try {
    $health = Invoke-RestMethod -Uri "http://127.0.0.1:$ApiPort/api/health" -TimeoutSec 5
    Write-Host ("API healthy: " + ($health | ConvertTo-Json -Compress))
  } catch {
    Write-Warning "API did not respond yet on port $ApiPort."
  }
} else {
  Write-Warning "node.exe not found. Frontend was deployed; start the API manually later."
}

Write-Host "DEPLOY_OK"
Write-Host "Deploy finished."
