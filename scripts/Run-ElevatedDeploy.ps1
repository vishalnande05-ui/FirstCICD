<#
.SYNOPSIS
  Runs Setup-IIS.ps1 and Deploy-App.ps1 as SYSTEM via Scheduled Task.
#>
param(
  [string]$ReleaseDir = "C:\Temp\TaskManagerDeploy",
  [switch]$SkipSetup
)

$ErrorActionPreference = "Stop"
$taskName = "VgnCICDDeploy"
$logFile = "C:\Temp\VgnCICD-deploy.log"
$runner = "C:\Temp\VgnCICD-run-deploy.ps1"
$marker = "C:\Temp\VgnCICD-DEPLOY_OK.txt"

New-Item -ItemType Directory -Force -Path $ReleaseDir | Out-Null
New-Item -ItemType Directory -Force -Path "C:\Temp" | Out-Null
Remove-Item $logFile, $marker, $runner -Force -ErrorAction SilentlyContinue

if (-not (Test-Path (Join-Path $ReleaseDir "frontend"))) {
  throw "Release frontend folder missing at $ReleaseDir\frontend"
}
if (-not (Test-Path (Join-Path $ReleaseDir "scripts\Deploy-App.ps1"))) {
  throw "Deploy script missing at $ReleaseDir\scripts\Deploy-App.ps1"
}

$setupLine = if ($SkipSetup) {
  'Write-Host "Skipping Setup-IIS"'
} else {
  "& '$ReleaseDir\scripts\Setup-IIS.ps1' -SiteName 'VgnCICD' -SitePath 'C:\inetpub\wwwroot\TaskManager' -SitePort 4000 -ApiPort 3000"
}

$runnerCode = @"
`$ErrorActionPreference = 'Stop'
try {
  Start-Transcript -Path '$logFile' -Force
  $setupLine
  & '$ReleaseDir\scripts\Deploy-App.ps1' -ReleaseDir '$ReleaseDir' -SiteName 'VgnCICD' -SitePath 'C:\inetpub\wwwroot\TaskManager'
  Set-Content -Path '$marker' -Value 'OK' -Encoding ASCII
}
catch {
  `$_ | Out-String | Tee-Object -FilePath '$logFile' -Append
  exit 1
}
finally {
  try { Stop-Transcript } catch {}
}
"@
Set-Content -Path $runner -Value $runnerCode -Encoding ASCII

# Prefer schtasks (works well over SSH for SYSTEM elevation)
$tr = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$runner`""
cmd.exe /c "schtasks /Create /TN `"$taskName`" /TR `"$tr`" /SC ONCE /ST 00:00 /RU SYSTEM /RL HIGHEST /F"
if ($LASTEXITCODE -ne 0) {
  throw "Failed to create scheduled task $taskName"
}
cmd.exe /c "schtasks /Run /TN `"$taskName`""
if ($LASTEXITCODE -ne 0) {
  throw "Failed to start scheduled task $taskName"
}

$deadline = (Get-Date).AddMinutes(15)
do {
  Start-Sleep -Seconds 3
  $state = (schtasks /Query /TN $taskName /FO LIST 2>$null | Select-String "Status:")
} while ((-not (Test-Path $marker)) -and (Get-Date) -lt $deadline)

cmd.exe /c "schtasks /Delete /TN `"$taskName`" /F" | Out-Null

if (Test-Path $logFile) {
  Write-Host "----- deploy log -----"
  Get-Content $logFile
  Write-Host "----- end log -----"
}

if (-not (Test-Path $marker)) {
  throw "Elevated deploy failed. No success marker at $marker"
}

$files = Get-ChildItem "C:\inetpub\wwwroot\TaskManager" -Recurse -File -ErrorAction SilentlyContinue
if (-not $files -or $files.Count -lt 1) {
  throw "Deploy reported OK but C:\inetpub\wwwroot\TaskManager is still empty"
}

Write-Host "Elevated deploy completed. IIS file count=$($files.Count)"
