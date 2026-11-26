# Step D: boot R1 recovery, wait for auto-return, collect diagnostics.
$ErrorActionPreference = 'Continue'
$pt = 'D:\Program Files\platform-tools'
$adb = "$pt\adb.exe"
$serial = 'YOUR_DEVICE_SERIAL'
$proj = 'D:\MatePad11\HarmonyOS7-DBY-W09'
$out = "$proj\outputs\candidate-r1"
$log = "$proj\outputs\flash-readiness\stepD-r1-run.log"
function Log($msg) { $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg; Write-Host $line; Add-Content -Path $log -Value $line }
Set-Content -Path $log -Value "=== Step D R1 recovery run $(Get-Date -Format o) ==="

Log 'adb reboot recovery (R1 initrd) ...'
& $adb -s $serial reboot recovery 2>&1 | ForEach-Object { Log "adb: $_" }

$start = Get-Date
$back = $false
for ($i = 0; $i -lt 120; $i++) {
    Start-Sleep -Seconds 3
    $dev = (& $adb devices 2>&1 | Out-String)
    if ($dev -match "$serial\s+device") {
        $bc = (& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()
        if ($bc -eq '1') {
            $elapsed = [int]((Get-Date) - $start).TotalSeconds
            Log "Android back after ${elapsed}s, boot_completed=1"
            $reason = (& $adb -s $serial shell getprop ro.boot.bootreason 2>&1 | Out-String).Trim()
            Log "ro.boot.bootreason=$reason"
            $back = $true
            break
        }
    }
    if ($i % 20 -eq 0) { Log "polling $([int]((Get-Date)-$start).TotalSeconds)s (adb device: $([bool]($dev -match $serial)))" }
}
if (-not $back) {
    Log 'R1 RECOVERY DID NOT RETURN to Android within 360s. Ask user to long-press power, then roll back.'
    exit 3
}

Log '--- collecting diagnostics ---'
$cmds = @(
    'ls -l /cache/h7-bringup/ /data/h7-bringup/ 2>&1',
    'cat /cache/h7-bringup/diag.txt 2>&1',
    'cat /data/h7-bringup/diag.txt 2>&1',
    'wc -c /cache/h7-bringup/kmsg-recovery.txt 2>&1; head -c 20000 /cache/h7-bringup/kmsg-recovery.txt 2>&1'
)
foreach ($c in $cmds) {
    $r = (& $adb -s $serial shell $c 2>&1 | Out-String)
    Log "--- $c`n$r"
}

Log '--- hashes after R1 run (normal boot chain must be unchanged) ---'
$h = (& $adb -s $serial shell "su --no-pty -c 'sha256sum /dev/block/by-name/boot /dev/block/by-name/ramdisk /dev/block/by-name/dtbo /dev/block/by-name/recovery_ramdisk'" 2>&1 | Out-String)
Log $h

# pull artefacts
& $adb -s $serial pull /cache/h7-bringup/diag.txt "$out\device-cache-diag.txt" 2>&1 | ForEach-Object { Log $_ }
& $adb -s $serial pull /cache/h7-bringup/kmsg-recovery.txt "$out\device-cache-kmsg.txt" 2>&1 | ForEach-Object { Log $_ }
& $adb -s $serial pull /data/h7-bringup/diag.txt "$out\device-data-diag.txt" 2>&1 | ForEach-Object { Log $_ }
Log 'STEP D completed; review diagnostics.'
exit 0
