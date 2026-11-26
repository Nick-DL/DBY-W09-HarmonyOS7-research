# Generic flash+test runner for a recovery_ramdisk image, with self-heal.
param(
    [Parameter(Mandatory = $true)][string]$Image,
    [Parameter(Mandatory = $true)][string]$Tag
)
$ErrorActionPreference = 'Continue'
$pt = 'D:\Program Files\platform-tools'
$adb = "$pt\adb.exe"
$fb = "$pt\fastboot.exe"
$serial = 'YOUR_DEVICE_SERIAL'
$proj = 'D:\MatePad11\HarmonyOS7-DBY-W09'
$base = "$proj\outputs\baseline-20261107"
$zero = "$proj\work\flash-session\misc-zero-2MiB.img"
$log = "$proj\outputs\flash-readiness\test-$Tag.log"
function Log($msg) { $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg; Write-Host $line; Add-Content -Path $log -Value $line }
Set-Content -Path $log -Value "=== recovery test $Tag $(Get-Date -Format o) ==="

$h = (Get-FileHash $Image -Algorithm SHA256).Hash.ToLower()
Log "image=$Image hash=$h"
$bc = (& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()
if ($bc -ne '1') { Log 'ABORT: device not booted'; exit 2 }

& $adb -s $serial push $Image /data/local/tmp/test-rd.img 2>&1 | Out-Null
$sh = (& $adb -s $serial shell "su --no-pty -c 'sha256sum /data/local/tmp/test-rd.img'" 2>&1 | Out-String).Trim()
if ($sh -notmatch $h) { Log "ABORT: staged hash mismatch: $sh"; exit 3 }
Log 'write recovery_ramdisk ...'
$w = (& $adb -s $serial shell "su --no-pty -c 'sync; dd if=/data/local/tmp/test-rd.img of=/dev/block/by-name/recovery_ramdisk bs=1048576 conv=fsync 2>&1; sync'" 2>&1 | Out-String).Trim()
Log $w
$rb = (& $adb -s $serial shell "su --no-pty -c 'sha256sum /dev/block/by-name/recovery_ramdisk'" 2>&1 | Out-String).Trim()
Log "readback: $rb"
if ($rb -notmatch $h) { Log 'ABORT: readback mismatch'; exit 4 }

Log 'reboot recovery ...'
& $adb -s $serial reboot recovery 2>&1 | Out-Null
$start = Get-Date
$result = 'timeout'
while (((Get-Date) - $start).TotalSeconds -lt 330) {
    Start-Sleep -Seconds 3
    if ((& $fb devices 2>&1 | Out-String) -match $serial) { $result = 'fastboot'; break }
    if ((& $adb devices 2>&1 | Out-String) -match "$serial\s+device") {
        if (((& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()) -eq '1') { $result = 'android'; break }
    }
}
Log "RESULT=$result after $([int]((Get-Date)-$start).TotalSeconds)s"
if ($result -eq 'fastboot') {
    Log 'SELF-HEAL: restoring stock recovery_ramdisk + zero misc'
    (& $fb -s $serial flash recovery_ramdisk "$base\recovery_ramdisk.img" 2>&1 | Out-String) | ForEach-Object { Log $_ }
    (& $fb -s $serial flash misc $zero 2>&1 | Out-String) | ForEach-Object { Log $_ }
    & $fb -s $serial reboot 2>&1 | Out-Null
    for ($i = 0; $i -lt 100; $i++) {
        Start-Sleep -Seconds 3
        if ((& $adb devices 2>&1 | Out-String) -match "$serial\s+device") {
            if (((& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()) -eq '1') { Log 'SELF-HEAL: Android back'; break }
        }
    }
    exit 10
}
if ($result -ne 'android') { Log 'TIMEOUT: need user to hold volume-down for fastboot'; exit 11 }

Log '--- misc stage log ---'
$miscTxt = (& $adb -s $serial shell "su --no-pty -c 'dd if=/dev/block/by-name/misc bs=4096 skip=16 count=8 2>/dev/null | strings'" 2>&1 | Out-String)
Log $miscTxt
Log '--- persistent logs ---'
Log (& $adb -s $serial shell "su --no-pty -c 'ls -la /cache/h7-bringup/ /data/h7-bringup/ 2>&1; echo ---DIAG---; cat /cache/h7-bringup/diag.txt 2>&1 | head -120'" 2>&1 | Out-String)
Log (& $adb -s $serial shell "su --no-pty -c 'cat /cache/h7-bringup/kmsg-recovery.txt 2>&1 | tail -60'" 2>&1 | Out-String)
$out = "$proj\outputs\flash-readiness\$Tag-logs"
New-Item -ItemType Directory -Force -Path $out | Out-Null
& $adb -s $serial shell "su --no-pty -c 'cat /cache/h7-bringup/diag.txt'" 2>&1 | Set-Content "$out\diag.txt"
& $adb -s $serial shell "su --no-pty -c 'cat /cache/h7-bringup/kmsg-recovery.txt'" 2>&1 | Set-Content "$out\kmsg.txt"
Log 'DONE'
exit 0
