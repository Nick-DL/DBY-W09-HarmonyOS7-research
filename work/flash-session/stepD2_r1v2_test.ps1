# R1v2 test: flash shim_v2 recovery_ramdisk, boot recovery, monitor, self-heal.
$ErrorActionPreference = 'Continue'
$pt = 'D:\Program Files\platform-tools'
$adb = "$pt\adb.exe"
$fb = "$pt\fastboot.exe"
$serial = 'YOUR_DEVICE_SERIAL'
$proj = 'D:\MatePad11\HarmonyOS7-DBY-W09'
$base = "$proj\outputs\baseline-20261107"
$r1v2 = "$proj\outputs\candidate-r1v2\recovery_ramdisk-bringup-r1v2.img"
$zero = "$proj\work\flash-session\misc-zero-2MiB.img"
$log = "$proj\outputs\flash-readiness\stepD2-r1v2.log"
function Log($msg) { $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg; Write-Host $line; Add-Content -Path $log -Value $line }
Set-Content -Path $log -Value "=== R1v2 test $(Get-Date -Format o) ==="
$EXPECT = '63a54b52e1fd982b527e2a26a2be7f20f8864c58976c08e787b8f9967e834ab0'

function Restore-Stock {
    Log 'SELF-HEAL: restoring stock recovery_ramdisk + zero misc + reboot'
    $r1 = (& $fb -s $serial flash recovery_ramdisk "$base\recovery_ramdisk.img" 2>&1 | Out-String); Log $r1
    $r2 = (& $fb -s $serial flash misc $zero 2>&1 | Out-String); Log $r2
    & $fb -s $serial reboot 2>&1 | Out-Null
    for ($i = 0; $i -lt 120; $i++) {
        Start-Sleep -Seconds 3
        $dev = (& $adb devices 2>&1 | Out-String)
        if ($dev -match "$serial\s+device") {
            $b = (& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()
            if ($b -eq '1') { Log 'SELF-HEAL: Android is back'; return $true }
        }
    }
    Log 'SELF-HEAL: Android did not return'; return $false
}

$bc = (& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()
Log "boot_completed before: $bc"
if ($bc -ne '1') { Log 'ABORT: not booted'; exit 2 }

Log '--- precondition: recovery_ramdisk must be stock ---'
$pre = (& $adb -s $serial shell "su --no-pty -c 'sha256sum /dev/block/by-name/recovery_ramdisk /dev/block/by-name/misc'" 2>&1 | Out-String).Trim()
Log $pre

$h = (Get-FileHash $r1v2 -Algorithm SHA256).Hash.ToLower()
Log "local r1v2 hash: $h"
if ($h -ne $EXPECT) { Log 'ABORT: local image hash mismatch'; exit 3 }

Log 'push r1v2 image ...'
& $adb -s $serial push $r1v2 /data/local/tmp/r1v2.img 2>&1 | ForEach-Object { Log $_ }
$sh = (& $adb -s $serial shell "su --no-pty -c 'sha256sum /data/local/tmp/r1v2.img'" 2>&1 | Out-String).Trim()
Log "device staged hash: $sh"
if ($sh -notmatch $EXPECT) { Log 'ABORT: staged hash mismatch'; exit 4 }

Log 'write r1v2 -> recovery_ramdisk ...'
$w = (& $adb -s $serial shell "su --no-pty -c 'sync; dd if=/data/local/tmp/r1v2.img of=/dev/block/by-name/recovery_ramdisk bs=1048576 conv=fsync 2>&1; sync'" 2>&1 | Out-String)
Log $w
$rb = (& $adb -s $serial shell "su --no-pty -c 'sha256sum /dev/block/by-name/recovery_ramdisk'" 2>&1 | Out-String).Trim()
Log "partition after write: $rb"
if ($rb -notmatch $EXPECT) { Log 'ABORT: readback mismatch'; exit 5 }

# snapshot misc before the test
$miscBefore = (& $adb -s $serial shell "su --no-pty -c 'dd if=/dev/block/by-name/misc bs=4096 count=24 2>/dev/null | sha256sum'" 2>&1 | Out-String).Trim()
Log "misc hash before: $miscBefore"

Log 'adb reboot recovery (R1v2) ...'
& $adb -s $serial reboot recovery 2>&1 | Out-Null

$deadline = (Get-Date).AddSeconds(330)
$result = 'timeout'
while ((Get-Date) -lt $deadline) {
    Start-Sleep -Seconds 3
    $fbo = (& $fb devices 2>&1 | Out-String)
    if ($fbo -match $serial) { $result = 'fastboot'; break }
    $dev = (& $adb devices 2>&1 | Out-String)
    if ($dev -match "$serial\s+device") {
        $b = (& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()
        if ($b -eq '1') { $result = 'android'; break }
    }
}
Log "RESULT: $result after $([int]((Get-Date) - ($deadline.AddSeconds(-330))).TotalSeconds)s"

if ($result -eq 'fastboot') {
    Restore-Stock | Out-Null
    exit 10
}
if ($result -ne 'android') {
    Log 'TIMEOUT: no Android and no fastboot. Ask user to hold volume-down for fastboot.'
    exit 11
}

Log '--- read misc diagnostics written by shim_v2/preinit ---'
$miscTxt = (& $adb -s $serial shell "su --no-pty -c 'dd if=/dev/block/by-name/misc bs=4096 skip=16 count=4 2>/dev/null | strings'" 2>&1 | Out-String)
Log "misc stage log:`n$miscTxt"

Log '--- persistent logs on /cache and /data ---'
$ls = (& $adb -s $serial shell "su --no-pty -c 'ls -la /cache/h7-bringup/ /data/h7-bringup/ 2>&1; echo ---; cat /cache/h7-bringup/diag.txt 2>&1 | head -100'" 2>&1 | Out-String)
Log $ls

Log '--- partition hashes after test ---'
$after = (& $adb -s $serial shell "su --no-pty -c 'sha256sum /dev/block/by-name/boot /dev/block/by-name/ramdisk /dev/block/by-name/dtbo /dev/block/by-name/recovery_ramdisk'" 2>&1 | Out-String)
Log $after
Log 'DONE'
exit 0
