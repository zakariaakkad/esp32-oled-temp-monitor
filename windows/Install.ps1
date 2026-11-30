param([ValidatePattern('^(auto|COM[0-9]+)$')][string]$Port='auto')
$ErrorActionPreference='Stop'
$principal=New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Open Windows PowerShell as administrator and run this installer again.' }
$library=Join-Path $PSScriptRoot 'sensor-library'
if (-not (Test-Path (Join-Path $library 'LibreHardwareMonitorLib.dll'))) { throw 'Extract the trusted official LibreHardwareMonitor .NET Framework release into windows/sensor-library first.' }
$base=Join-Path $env:LOCALAPPDATA 'ESP32OLEDTempMonitor'
$runtime=Join-Path $base ('runtime-'+(Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
New-Item -ItemType Directory -Path $runtime -Force | Out-Null
Copy-Item -LiteralPath $library -Destination $runtime -Recurse
foreach ($file in @('Monitor.ps1','GpuTemperature.cs','Install-Autostart.ps1','Stop-Monitor.ps1')) {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $file) -Destination $runtime
}
# Only trust and unblock files the user obtained from the official release and this repository.
Get-ChildItem -LiteralPath $runtime -Recurse -File | Where-Object { $_.Extension -in '.dll','.ps1','.cs' } | Unblock-File
$runtime | Set-Content (Join-Path $base 'latest-runtime.txt')
$taskName='ESP32 Laptop Temperatures'
$task=Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
if ($task) { Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue; Start-Sleep -Seconds 2 }
Write-Host "Runtime: $runtime"
Write-Host 'Testing three display updates with real readings. Null means the corresponding sensor is not available.'
try { & (Join-Path $runtime 'Monitor.ps1') -Port $Port -Samples 3 } catch { Write-Warning $_.Exception.Message }
if (Test-Path (Join-Path $runtime 'monitor.log')) { Get-Content (Join-Path $runtime 'monitor.log') -Tail 12 }
Write-Host 'Check that actual CPU/GPU numbers appear on the OLED.'
Write-Host "Run continuously: & '$runtime\Monitor.ps1' -Port $Port"
Write-Host "Install hidden logon autostart: & '$runtime\Install-Autostart.ps1' -Port $Port"
Write-Host 'The existing task was stopped, not deleted. Install autostart to point it at this runtime.'
