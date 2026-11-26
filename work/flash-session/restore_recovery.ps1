# Restore stock recovery partition and verify the full boot-chain baseline.
$ErrorActionPreference = 'Continue'
$pt = 'D:\Program Files\platform-tools'
$adb = "$pt\adb.exe"
$serial = 'YOUR_DEVICE_SERIAL'
$proj = 'D:\MatePad11\HarmonyOS7-DBY-W09'
$stock = "$proj\outputs\flash-readiness\backup\recovery.live.img"
$stockRd = "$proj\outputs\baseline-20261107\recovery_ramdisk.img"
$log = "$proj\outputs\flash-readiness\restore-recovery.log"
function Log($msg) { $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg; Write-Host $line; Add-Content -Path $log -Value $line }
Set-Content -Path $log -Value "restore recovery $(Get-Date -Format o)"
$EXPECT = (Get-FileHash $stock).Hash.ToLower()
$EXPRD = (Get-FileHash $stockRd).Hash.ToLower()
Log "expected recovery=$EXPECT rd=$EXPRD"
$bc = (& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()
Log "boot_completed=$bc"
if ($bc -ne '1') { Log 'ABORT not in Android'; exit 2 }
& $adb -s $serial push $stock /data/local/tmp/stock-recovery.img 2>&1 | Out-Null
& $adb -s $serial push $stockRd /data/local/tmp/stock-recovery-ramdisk.img 2>&1 | Out-Null
$cmd = "dd if=/data/local/tmp/stock-recovery.img of=/dev/block/by-name/recovery bs=1048576 conv=fsync; dd if=/data/local/tmp/stock-recovery-ramdisk.img of=/dev/block/by-name/recovery_ramdisk bs=1048576 conv=fsync; sync; sha256sum /dev/block/by-name/recovery /dev/block/by-name/recovery_ramdisk /dev/block/by-name/boot /dev/block/by-name/ramdisk /dev/block/by-name/dtbo"
$r = (& $adb -s $serial shell "su --no-pty -c '$cmd'" 2>&1 | Out-String)
Log $r
$ok = $true
foreach ($pair in @(@($EXPECT,'recovery'), @($EXPRD,'recovery_ramdisk'),
        @('678e06c999c95590cd1aaca4ff0760e75a08d671b40afe9dce23e482ad9e6163','boot'),
        @('5c20e4781f701e075ab30d3f8389172435e5591579bb5971f1b29331862fddc0','ramdisk'),
        @('51a5d7b81bc149765c1b4038e9aba5917392cd7370e029ea9f1b2933a8970c0c','dtbo'))) {
    if ($r -notmatch $pair[0]) { Log "MISMATCH: $($pair[1])"; $ok = $false }
}
if ($ok) { Log 'BASELINE RESTORED AND VERIFIED (recovery/recovery_ramdisk/boot/ramdisk/dtbo all match)' } else { Log 'VERIFY FAILED' ; exit 3 }
exit 0
