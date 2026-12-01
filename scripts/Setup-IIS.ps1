#Requires -RunAsAdministrator
<#
.SYNOPSIS
  One-time Windows server setup for Task Manager on IIS (port 4000) + Node API (port 3000).
#>
param(
  [string]$SiteName = "TaskManager",
  [string]$SitePath = "C:\inetpub\wwwroot\TaskManager",
  [string]$ApiPath = "C:\apps\TaskManagerApi",
  [int]$SitePort = 4000,
  [int]$ApiPort = 3000
)

$ErrorActionPreference = "Stop"

Write-Host "==> Enabling IIS features"
$features = @(
  "IIS-WebServerRole",
  "IIS-WebServer",
  "IIS-CommonHttpFeatures",
  "IIS-StaticContent",
  "IIS-DefaultDocument",
  "IIS-DirectoryBrowsing",
  "IIS-HttpErrors",
  "IIS-ApplicationDevelopment",
  "IIS-HealthAndDiagnostics",
  "IIS-HttpLogging",
  "IIS-Security",
  "IIS-RequestFiltering",
  "IIS-Performance",
  "IIS-WebServerManagementTools",
  "IIS-ManagementConsole"
)
foreach ($feature in $features) {
  Enable-WindowsOptionalFeature -Online -FeatureName $feature -All -NoRestart -ErrorAction SilentlyContinue | Out-Null
}

Import-Module WebAdministration -ErrorAction Stop

Write-Host "==> Creating folders"
New-Item -ItemType Directory -Force -Path $SitePath | Out-Null
New-Item -ItemType Directory -Force -Path $ApiPath | Out-Null
New-Item -ItemType Directory -Force -Path "C:\Temp\TaskManagerDeploy" | Out-Null

if (-not (Test-Path "IIS:\AppPools\$SiteName")) {
  Write-Host "==> Creating app pool $SiteName"
  New-WebAppPool -Name $SiteName | Out-Null
  Set-ItemProperty "IIS:\AppPools\$SiteName" -Name managedRuntimeVersion -Value ""
}

$existing = Get-Website -Name $SiteName -ErrorAction SilentlyContinue
if (-not $existing) {
  Write-Host "==> Creating IIS site $SiteName on port $SitePort"
  New-Website -Name $SiteName -Port $SitePort -PhysicalPath $SitePath -ApplicationPool $SiteName | Out-Null
} else {
  Write-Host "==> Updating IIS site $SiteName"
  Set-ItemProperty "IIS:\Sites\$SiteName" -Name physicalPath -Value $SitePath
  Set-ItemProperty "IIS:\Sites\$SiteName" -Name applicationPool -Value $SiteName
  $binding = "*:${SitePort}:"
  $hasBinding = (Get-WebBinding -Name $SiteName | Where-Object { $_.bindingInformation -eq $binding })
  if (-not $hasBinding) {
    New-WebBinding -Name $SiteName -Protocol http -Port $SitePort -IPAddress "*"
  }
}

Start-Website -Name $SiteName -ErrorAction SilentlyContinue

Write-Host "==> Opening firewall ports $SitePort and $ApiPort"
New-NetFirewallRule -DisplayName "TaskManager IIS $SitePort" -Direction Inbound -Protocol TCP -LocalPort $SitePort -Action Allow -ErrorAction SilentlyContinue | Out-Null
New-NetFirewallRule -DisplayName "TaskManager API $ApiPort" -Direction Inbound -Protocol TCP -LocalPort $ApiPort -Action Allow -ErrorAction SilentlyContinue | Out-Null

Write-Host "==> Ensuring Node.js is available"
if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
  $winget = Get-Command winget -ErrorAction SilentlyContinue
  if ($winget) {
    winget install OpenJS.NodeJS.LTS --accept-package-agreements --accept-source-agreements
  } else {
    throw "Node.js is not installed. Install Node.js LTS, then re-run this script."
  }
}

Write-Host "Setup complete."
Write-Host "Frontend URL: http://$((Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' } | Select-Object -First 1).IPAddress):$SitePort"
Write-Host "API health:   http://localhost:$ApiPort/api/health"
