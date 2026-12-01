<#
.SYNOPSIS
  Runs Setup-IIS.ps1 (optional) and Deploy-App.ps1 as SYSTEM via Scheduled Task.
  Use this from SSH / CI because interactive UAC elevation is not available.
#>
param(
  [string]$ReleaseDir = "C:\Temp\TaskManagerDeploy",
  [switch]$SkipSetup
)

$ErrorActionPreference = "Stop"
$taskName = "TaskManagerIISDeploy"
$logFile = "C:\Temp\TaskManagerDeploy\deploy.log"
$runner = "C:\Temp\TaskManagerDeploy\run-deploy-once.ps1"

New-Item -ItemType Directory -Force -Path $ReleaseDir | Out-Null

$setupLine = if ($SkipSetup) {
  'Write-Host "Skipping Setup-IIS"'
} else {
  " & '$ReleaseDir\scripts\Setup-IIS.ps1' -SiteName 'VgnCICD' -SitePath 'C:\inetpub\wwwroot\TaskManager' -SitePort 4000 -ApiPort 3000"
}

@"
`$ErrorActionPreference = 'Stop'
Start-Transcript -Path '$logFile' -Force
try {
  $setupLine
  & '$ReleaseDir\scripts\Deploy-App.ps1' -ReleaseDir '$ReleaseDir' -SiteName 'VgnCICD' -SitePath 'C:\inetpub\wwwroot\TaskManager'
  Write-Host 'DEPLOY_OK'
} catch {
  Write-Host ('DEPLOY_FAIL: ' + `$_.Exception.Message)
  throw
} finally {
  Stop-Transcript
}
"@ | Set-Content -Path $runner -Encoding UTF8

Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue

$action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$runner`""
$principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
Register-ScheduledTask -TaskName $taskName -Action $action -Principal $principal -Settings $settings -Force | Out-Null

Start-ScheduledTask -TaskName $taskName

$deadline = (Get-Date).AddMinutes(15)
do {
  Start-Sleep -Seconds 3
  $state = (Get-ScheduledTask -TaskName $taskName).State
} while ($state -eq "Running" -and (Get-Date) -lt $deadline)

Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue

if (Test-Path $logFile) {
  Get-Content $logFile
}

if (-not (Test-Path $logFile) -or -not (Select-String -Path $logFile -Pattern "DEPLOY_OK" -Quiet)) {
  throw "Elevated deploy did not finish successfully. See $logFile"
}

Write-Host "Elevated deploy completed."
