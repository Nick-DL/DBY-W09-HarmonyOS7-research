# run-lab.ps1 - PC-side helper for the Android-side H7 lab (h7lab).
# Usage examples:
#   .\run-lab.ps1 -Action up
#   .\run-lab.ps1 -Action exec -Cmd "/system/bin/sh -c 'id; ls /'"
#   .\run-lab.ps1 -Action spawn -Name render -Cmd "/system/bin/render_service"
#   .\run-lab.ps1 -Action tail -Name render
#   .\run-lab.ps1 -Action ps
#   .\run-lab.ps1 -Action down
param(
    [Parameter(Mandatory = $true)][ValidateSet('push','up','down','status','ps','exec','spawn','stop','tail','svc','killall','devmode','shadow','mounts','clean','runscript')]
    [string]$Action,
    [string]$Cmd = '',
    [string]$Name = '',
    [string]$Value = '',
    [string]$Script = '',
    [int]$Lines = 60,
    [string]$Serial = 'YOUR_DEVICE_SERIAL'
)
$ErrorActionPreference = 'Continue'
$adb = 'D:\Program Files\platform-tools\adb.exe'
$proj = 'D:\MatePad11\HarmonyOS7-DBY-W09'
$lab = '/data/local/tmp/h7lab'
$dev = '/data/local/tmp'

function Run-Sh([string]$sh) {
    & $adb -s $Serial shell "su --no-pty -c '$sh'" 2>&1 | Out-String
}
function Push-File([string]$local, [string]$remote) {
    & $adb -s $Serial push $local "$dev/$remote" 2>&1 | Out-Null
}

switch ($Action) {
    'push' {
        Push-File "$proj\work\h7lab\h7lab" 'h7lab'
        Push-File "$proj\work\h7lab\lab-upper.tar" 'lab-upper.tar'
        Run-Sh "chmod 755 $lab; echo pushed" | Out-Host
    }
    'up' {
        Run-Sh "$lab up" | Out-Host
    }
    'down' {
        Run-Sh "$lab down" | Out-Host
    }
    'clean' {
        Run-Sh "$lab down; rm -rf /data/h7-lab; echo cleaned" | Out-Host
    }
    'status' {
        Run-Sh "$lab status" | Out-Host
    }
    'ps' {
        Run-Sh "$lab ps" | Out-Host
    }
    'killall' {
        Run-Sh "$lab killall" | Out-Host
    }
    'devmode' {
        Run-Sh "$lab devmode $Value" | Out-Host
    }
    'tail' {
        if (-not $Name) { Write-Host 'tail needs -Name'; exit 1 }
        $raw = Run-Sh "$lab tail $Name $Lines"
        # filter H7 hilog connection spam for readability
        ($raw -split "`n" | Where-Object { $_ -notmatch 'HiLogBase' }) -join "`n"
    }
    'stop' {
        if (-not $Name) { Write-Host 'stop needs -Name'; exit 1 }
        Run-Sh "$lab stop $Name" | Out-Host
    }
    'spawn' {
        if (-not $Name -or -not $Cmd) { Write-Host 'spawn needs -Name and -Cmd'; exit 1 }
        Run-Sh "$lab spawn $Name $Cmd" | Out-Host
        Start-Sleep -Milliseconds 400
        Run-Sh "$lab ps" | Out-Host
    }
    'exec' {
        if (-not $Cmd) { Write-Host 'exec needs -Cmd'; exit 1 }
        $raw = Run-Sh "$lab exec $Cmd"
        ($raw -split "`n" | Where-Object { $_ -notmatch 'HiLogBase' }) -join "`n" | Out-Host
    }
    'svc' {
        Run-Sh "$lab svc $Value" | Out-Host
    }
    'shadow' {
        Run-Sh "$lab shadow" | Out-Host
    }
    'mounts' {
        $raw = Run-Sh "$lab mounts"
        ($raw -split "`n" | Where-Object { $_ -match 'h7-lab| /usr | /dev ' }) -join "`n" | Out-Host
    }
    'runscript' {
        if (-not $Script) { Write-Host 'runscript needs -Script <local .sh path>'; exit 1 }
        $leaf = Split-Path $Script -Leaf
        Run-Sh "mkdir -p /data/h7-lab/logs" | Out-Null
        & $adb -s $Serial push $Script "/data/h7-lab/logs/$leaf" 2>&1 | Out-Null
        $raw = Run-Sh "$lab exec /system/bin/sh /log/lab/$leaf"
        ($raw -split "`n" | Where-Object { $_ -notmatch 'HiLogBase' }) -join "`n" | Out-Host
    }
}
