# K1 test: flash custom-kernel recovery.img + C5 initrd, boot recovery, observe, restore stock.
$ErrorActionPreference = 'Continue'
$pt = 'D:\Program Files\platform-tools'
$adb = "$pt\adb.exe"; $fb = "$pt\fastboot.exe"
$serial = 'YOUR_DEVICE_SERIAL'
$proj = 'D:\MatePad11\HarmonyOS7-DBY-W09'
$k1 = "$proj\outputs\candidate-k1\recovery-k1-custom-kernel.img"
$c5 = "$proj\outputs\candidate-h7-c5\recovery_ramdisk-h7-c5.img"
$stockRecovery = "$proj\outputs\flash-readiness\backup\recovery.live.img"
$stockRd = "$proj\outputs\baseline-20261107\recovery_ramdisk.img"
$log = "$proj\outputs\flash-readiness\k1-custom-kernel-test.log"
function Log($msg) { $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg; Write-Host $line; Add-Content -Path $log -Value $line }
Set-Content -Path $log -Value "K1 custom kernel test $(Get-Date -Format o)"

$EXPECT_K1 = (Get-FileHash $k1).Hash.ToLower()
$EXPECT_C5 = (Get-FileHash $c5).Hash.ToLower()
$EXPECT_STOCKREC = (Get-FileHash $stockRecovery).Hash.ToLower()
$EXPECT_STOCKRD = (Get-FileHash $stockRd).Hash.ToLower()
Log "k1=$EXPECT_K1 c5=$EXPECT_C5 stockrec=$EXPECT_STOCKREC stockrd=$EXPECT_STOCKRD"

function Restore-Stock([string]$why) {
    Log "RESTORING stock recovery images ($why)"
    & $adb -s $serial push $stockRecovery /data/local/tmp/stock-recovery.img 2>&1 | Out-Null
    & $adb -s $serial push $stockRd /data/local/tmp/stock-recovery-ramdisk.img 2>&1 | Out-Null
    $cmd = "dd if=/data/local/tmp/stock-recovery.img of=/dev/block/by-name/recovery bs=1048576 conv=fsync; dd if=/data/local/tmp/stock-recovery-ramdisk.img of=/dev/block/by-name/recovery_ramdisk bs=1048576 conv=fsync; sync; sha256sum /dev/block/by-name/recovery /dev/block/by-name/recovery_ramdisk"
    $r = (& $adb -s $serial shell "su --no-pty -c '$cmd'" 2>&1 | Out-String)
    Log "restore result: $r"
    if (($r -match $EXPECT_STOCKREC) -and ($r -match $EXPECT_STOCKRD)) { Log 'RESTORE VERIFIED' } else { Log 'RESTORE VERIFY FAILED' }
}

$bc = (& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()
Log "boot_completed: $bc"
if ($bc -ne '1') { Log 'ABORT: not in Android'; exit 2 }

Log 'pre-state:'
$pre = (& $adb -s $serial shell "su --no-pty -c 'sha256sum /dev/block/by-name/recovery /dev/block/by-name/recovery_ramdisk /dev/block/by-name/boot'" 2>&1 | Out-String)
Log $pre

& $adb -s $serial push $k1 /data/local/tmp/k1-recovery.img 2>&1 | Out-Null
& $adb -s $serial push $c5 /data/local/tmp/k1-initrd.img 2>&1 | Out-Null
$h = (& $adb -s $serial shell "su --no-pty -c 'sha256sum /data/local/tmp/k1-recovery.img /data/local/tmp/k1-initrd.img'" 2>&1 | Out-String)
Log "staged: $h"
if (($h -notmatch $EXPECT_K1) -or ($h -notmatch $EXPECT_C5)) { Log 'ABORT staging mismatch'; exit 3 }

$ddcmd = "dd if=/data/local/tmp/k1-recovery.img of=/dev/block/by-name/recovery bs=1048576 conv=fsync; dd if=/data/local/tmp/k1-initrd.img of=/dev/block/by-name/recovery_ramdisk bs=1048576 conv=fsync; sync; sha256sum /dev/block/by-name/recovery /dev/block/by-name/recovery_ramdisk"
$w = (& $adb -s $serial shell "su --no-pty -c '$ddcmd'" 2>&1 | Out-String)
Log "write/readback: $w"
if (($w -notmatch $EXPECT_K1) -or ($w -notmatch $EXPECT_C5)) { Log 'readback mismatch'; Restore-Stock 'readback mismatch'; exit 4 }

Log 'reboot recovery (custom kernel)'
& $adb -s $serial reboot recovery 2>&1 | Out-Null
$start = Get-Date
$result = 'timeout'
while (((Get-Date) - $start).TotalSeconds -lt 300) {
    Start-Sleep -Seconds 3
    if ((& $fb devices 2>&1 | Out-String) -match $serial) { $result = 'fastboot'; break }
    if ((& $adb devices 2>&1 | Out-String) -match "$serial\s+device") {
        $b = (& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()
        if ($b -eq '1') { $result = 'android'; break }
    }
}
Log "RESULT=$result after $([int]((Get-Date)-$start).TotalSeconds)s"

if ($result -eq 'fastboot') {
    Log 'restoring via fastboot'
    (& $fb -s $serial flash recovery $stockRecovery 2>&1 | Out-String) | ForEach-Object { Log $_ }
    (& $fb -s $serial flash recovery_ramdisk $stockRd 2>&1 | Out-String) | ForEach-Object { Log $_ }
    & $fb -s $serial reboot 2>&1 | Out-Null
    for ($i = 0; $i -lt 100; $i++) { Start-Sleep -Seconds 3; if (((& $adb devices 2>&1 | Out-String) -match "$serial\s+device") -and (((& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()) -eq '1')) { Log 'Android back'; break } }
    exit 10
}
if ($result -eq 'timeout') { Log 'TIMEOUT: device did not return; need manual power cycle before restore'; exit 11 }

Log 'collecting logs via device script'
$collect = "$proj\work\lead-analysis\collect_k1_logs.sh"
& $adb -s $serial push $collect /data/local/tmp/collect_k1_logs.sh 2>&1 | Out-Null
$cl = (& $adb -s $serial shell "su --no-pty -c 'sh /data/local/tmp/collect_k1_logs.sh'" 2>&1 | Out-String)
$cl | Set-Content "$proj\outputs\candidate-k1\k1-device-logs.txt"
Log ($cl.Substring(0, [Math]::Min(4000, $cl.Length)))

Restore-Stock 'test finished'
Log 'K1 TEST DONE'
exit 0
