param([string]$Port = 'auto', [int]$Samples = 0)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$log = Join-Path $root 'monitor.log'
$status = Join-Path $root 'status.json'
$mutex = New-Object System.Threading.Mutex($false, 'Local\ESP32LaptopTemperature')
$owned = $false
try { $owned = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $owned = $true }
if (-not $owned) { $mutex.Dispose(); throw 'Monitor already running. Stop the scheduled task first.' }
$computer = $null; $serial = $null; $seq = 0; $count = 0
$gpuReady = $false; $retry = [DateTime]::MinValue
$testTimer = [Diagnostics.Stopwatch]::StartNew()
$script:lastDiag = ''
function Log([string]$message) {
    if ((Test-Path $log) -and (Get-Item $log).Length -gt 1048576) { Move-Item $log ($log+'.old') -Force }
    Add-Content -LiteralPath $log -Value ('{0:o} {1}' -f [DateTimeOffset]::Now,$message)
}
function Save-Status($value) {
    $value | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $status -Encoding UTF8
}
function Close-Port($p) {
    if ($null -ne $p) { try { $p.Dispose() } catch { Log ('Serial cleanup: '+$_.Exception.Message) } }
}
function Receive($p,[string]$kind,[int]$id=-1,[int]$timeout=2000) {
    $timer=[Diagnostics.Stopwatch]::StartNew()
    while ($timer.ElapsedMilliseconds -lt $timeout) {
        try { $line=$p.ReadLine() } catch [TimeoutException] { continue }
        try { $reply=$line | ConvertFrom-Json } catch { continue }
        if ($reply.type -eq $kind -and ($id -lt 0 -or $reply.seq -eq $id)) { return $reply }
    }
    return $null
}
function Open-Display {
    $available=@([System.IO.Ports.SerialPort]::GetPortNames() | Sort-Object)
    $names=if ($Port -eq 'auto') { $available } else { @($Port) }
    $excluded=@()
    $ex=Join-Path $root 'excluded-serial-devices.json'
    if (Test-Path $ex) { $excluded=@(Get-Content $ex -Raw | ConvertFrom-Json) }
    $diag=@('Windows ports: '+($available -join ','))
    foreach ($name in $names) {
        if ($name -notin $available -or $name -in $excluded) { continue }
        $p=$null; $keep=$false
        try {
            $p=New-Object System.IO.Ports.SerialPort($name,115200)
            $p.DtrEnable=$false; $p.RtsEnable=$false; $p.ReadTimeout=200; $p.WriteTimeout=1500; $p.NewLine="`n"
            $p.Open(); Start-Sleep -Milliseconds 350; $p.DiscardInBuffer()
            for ($n=0;$n -lt 2;$n++) {
                $p.WriteLine('{"hello":"laptop-temp-v1"}')
                $r=Receive $p 'ready' -1 1800
                if ($null -ne $r -and $r.device -eq 'laptop-temp-v1' -and $r.width -gt 0) { $keep=$true; return $p }
            }
            $diag+= "$name no valid handshake"
        } catch { $diag+= "$name : $($_.Exception.Message)" }
        finally { if (-not $keep) { Close-Port $p } }
    }
    $message=$diag -join '; '
    if ($message -ne $script:lastDiag) { Log $message; $script:lastDiag=$message }
    return $null
}
function Round-Temp($v) { if ($null -ne $v -and $v -gt 0 -and $v -le 125) { return [int][Math]::Round([double]$v,[MidpointRounding]::AwayFromZero) }; return $null }
function Read-Sensors($device) {
    $cpuSensors=@(); $gpuSensors=@()
    foreach ($hw in $device.Hardware) {
        try {
            $hw.Update()
            $s=@($hw.Sensors | Where-Object { $_.SensorType -eq 'Temperature' -and $null -ne $_.Value -and $_.Value -gt 0 -and $_.Value -le 125 })
            if ($hw.HardwareType -eq 'Cpu') { $cpuSensors+=$s }
            elseif ([string]$hw.HardwareType -match '^Gpu') {
                $gpuSensors+=@($s | Where-Object { $_.Name -match '^GPU Core$|^GPU Temperature$' })
            }
        } catch { Log ('Sensor update: '+$_.Exception.Message) }
    }
    $c=$cpuSensors | Where-Object { $_.Name -match 'Tctl/Tdie|CPU Package' } | Select-Object -First 1
    if ($null -eq $c) { $c=$cpuSensors | Sort-Object Value -Descending | Select-Object -First 1 }
    $g=$gpuSensors | Sort-Object Value -Descending | Select-Object -First 1
    return @{cpu=(Round-Temp $c.Value);gpu=(Round-Temp $g.Value);cpuSensor=$c.Name;gpuSensor=$g.Name}
}
try {
    Log 'Monitor started'
    Save-Status @{time=[DateTimeOffset]::Now.ToString('o');connected=$false}
    try { if (-not ('LaptopGpuTemperature' -as [type])) { Add-Type -Path (Join-Path $root 'GpuTemperature.cs') }; $gpuReady=$true } catch { Log ('WDDM initialization: '+$_.Exception.Message) }
    while ($true) {
        if ($Samples -gt 0 -and $testTimer.Elapsed.TotalSeconds -gt 60) { throw 'Diagnostic timed out; inspect monitor.log and the COM port.' }
        $timer=[Diagnostics.Stopwatch]::StartNew()
        if ($null -eq $computer -and [DateTime]::UtcNow -ge $retry) {
            $retry=[DateTime]::UtcNow.AddSeconds(15)
            try {
                if (-not ('LibreHardwareMonitor.Hardware.Computer' -as [type])) { [void][Reflection.Assembly]::LoadFrom((Join-Path $root 'sensor-library\LibreHardwareMonitorLib.dll')) }
                $computer=New-Object LibreHardwareMonitor.Hardware.Computer
                $computer.IsCpuEnabled=$true; $computer.IsGpuEnabled=$true
                $computer.Open(); Log 'LibreHardwareMonitor opened'
            } catch {
                Log ('CPU/GPU library: '+$_.Exception.ToString())
                if ($null -ne $computer) { try { $computer.Close() } catch {} }; $computer=$null
            }
        }
        if ($null -eq $serial -or -not $serial.IsOpen) {
            Close-Port $serial; $serial=Open-Display
            if ($null -eq $serial) { Save-Status @{time=[DateTimeOffset]::Now.ToString('o');connected=$false}; Start-Sleep -Seconds 2; continue }
            Log ('Connected to '+$serial.PortName); $script:lastDiag=''
        }
        $reading=@{cpu=$null;gpu=$null;cpuSensor=$null;gpuSensor=$null}
        if ($null -ne $computer) { try { $reading=Read-Sensors $computer } catch { Log ('Sensor read: '+$_.Exception.Message) } }
        if ($null -eq $reading.gpu -and $gpuReady) {
            try {
                $reading.gpu=Round-Temp ([LaptopGpuTemperature]::Read())
                if ($null -ne $reading.gpu) { $reading.gpuSensor='Windows WDDM GPU temperature' }
            } catch { Log ('GPU read: '+$_.Exception.Message) }
        }
        try {
            $seq++; $serial.WriteLine((@{seq=$seq;cpu=$reading.cpu;gpu=$reading.gpu} | ConvertTo-Json -Compress))
            $ack=Receive $serial 'ack' $seq 2500
            if ($null -eq $ack -or $ack.display -ne $true -or $ack.cpu -ne $reading.cpu -or $ack.gpu -ne $reading.gpu) { throw 'No matching display acknowledgement' }
            $s=[ordered]@{time=[DateTimeOffset]::Now.ToString('o');connected=$true;port=$serial.PortName;cpu=$reading.cpu;gpu=$reading.gpu;cpuSensor=$reading.cpuSensor;gpuSensor=$reading.gpuSensor;displayAcknowledged=$true;seq=$seq}
            Save-Status $s
            if ($Samples -gt 0) { $s | ConvertTo-Json -Compress; $count++; if ($count -ge $Samples) { break } }
        } catch {
            Log ('Connection: '+$_.Exception.Message); Close-Port $serial; $serial=$null
            Save-Status @{time=[DateTimeOffset]::Now.ToString('o');connected=$false;error=$_.Exception.Message}
        }
        $remaining=1000-[int]$timer.ElapsedMilliseconds
        if ($remaining -gt 0) { Start-Sleep -Milliseconds $remaining }
    }
} finally {
    Close-Port $serial
    if ($null -ne $computer) { try { $computer.Close() } catch {} }
    $mutex.ReleaseMutex(); $mutex.Dispose()
}
