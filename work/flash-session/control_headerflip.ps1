# Control test: flash header-flipped recovery.img, boot recovery, observe acceptance.
$ErrorActionPreference = 'Continue'
$pt = 'D:\Program Files\platform-tools'
$adb = "$pt\adb.exe"; $fb = "$pt\fastboot.exe"
$serial = 'YOUR_DEVICE_SERIAL'
$proj = 'D:\MatePad11\HarmonyOS7-DBY-W09'
$img = "$proj\outputs\candidate-control\recovery-control-headerflip.img"
$log = "$proj\outputs\flash-readiness\control-headerflip.log"
function Log($msg) { $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg; Write-Host $line; Add-Content -Path $log -Value $line }
Set-Content -Path $log -Value "control headerflip $(Get-Date -Format o)"
$EXPECT = (Get-FileHash $img).Hash.ToLower()
Log "control hash $EXPECT"
if (((& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()) -ne '1') { Log 'ABORT not in Android'; exit 2 }
& $adb -s $serial push $img /data/local/tmp/control-recovery.img 2>&1 | Out-Null
$h = (& $adb -s $serial shell "su --no-pty -c 'sha256sum /data/local/tmp/control-recovery.img'" 2>&1 | Out-String).Trim()
if ($h -notmatch $EXPECT) { Log 'ABORT staging mismatch'; exit 3 }
$w = (& $adb -s $serial shell "su --no-pty -c 'dd if=/data/local/tmp/control-recovery.img of=/dev/block/by-name/recovery bs=1048576 conv=fsync; sync; sha256sum /dev/block/by-name/recovery'" 2>&1 | Out-String)
Log "write: $w"
if ($w -notmatch $EXPECT) { Log 'ABORT readback mismatch'; exit 4 }
Log 'reboot recovery (header-flipped stock image)'
& $adb -s $serial reboot recovery 2>&1 | Out-Null
$start = Get-Date
$result = 'none'
while (((Get-Date) - $start).TotalSeconds -lt 90) {
    Start-Sleep -Seconds 3
    if ((& $fb devices 2>&1 | Out-String) -match $serial) { $result = 'fastboot'; break }
    if ((& $adb devices 2>&1 | Out-String) -match "$serial\s+device") {
        $b = (& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()
        if ($b -eq '1') { $result = 'android'; break }
    }
}
Log "RESULT=$result after $([int]((Get-Date)-$start).TotalSeconds)s"
if ($result -eq 'fastboot') { Log 'CONTRL: modified recovery.img REJECTED by bootloader (fastboot fallback)' }
elseif ($result -eq 'android') { Log 'CONTRL: device booted Android (recovery attempt aborted silently)' }
else { Log 'CONTRL: no adb/fastboot -> likely stock recovery UI is showing (image accepted)' }
exit 0
