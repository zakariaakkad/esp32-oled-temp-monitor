Stop-ScheduledTask -TaskName 'ESP32 Laptop Temperatures' -ErrorAction SilentlyContinue
Write-Host 'Scheduled monitor stopped. A foreground monitor must be stopped with Ctrl+C.'
