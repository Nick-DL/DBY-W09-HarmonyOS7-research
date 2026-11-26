# Step C: write R1 recovery_ramdisk image (36 MiB) with read-back verification.
$ErrorActionPreference = 'Continue'
$pt = 'D:\Program Files\platform-tools'
$adb = "$pt\adb.exe"
$serial = 'YOUR_DEVICE_SERIAL'
$proj = 'D:\MatePad11\HarmonyOS7-DBY-W09'
$log = "$proj\outputs\flash-readiness\stepC-write-r1.log"
function Log($msg) { $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg; Write-Host $line; Add-Content -Path $log -Value $line }
Set-Content -Path $log -Value "=== Step C write R1 recovery_ramdisk $(Get-Date -Format o) ==="

$EXPECT_IMG = '356638417440c327195e14093dec0b257d6b98bdb75050c1ac106e08d194137a'
$EXPECT_STOCK = 'b6fa03712bc979964f6f1a703a841a201e6116edfe80e994b280ab7b62ab2295'

$bc = (& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()
Log "boot_completed: $bc"
if ($bc -ne '1') { Log 'ABORT: device not booted'; exit 2 }

# check image staged on device
$hash = (& $adb -s $serial shell "su --no-pty -c 'sha256sum /data/local/tmp/r1-ramdisk.img'" 2>&1 | Out-String).Trim()
Log "staged image hash: $hash"
if ($hash -notmatch $EXPECT_IMG) { Log 'ABORT: staged R1 image hash mismatch'; exit 3 }

# check stock rollback image staged
$rb = (& $adb -s $serial shell "su --no-pty -c 'sha256sum /data/h7-bringup/rollback/recovery_ramdisk-stock.img'" 2>&1 | Out-String).Trim()
Log "rollback image hash: $rb"
if ($rb -notmatch $EXPECT_STOCK) { Log 'ABORT: rollback image missing/mismatch'; exit 4 }

# current partition state
$before = (& $adb -s $serial shell "su --no-pty -c 'sha256sum /dev/block/by-name/recovery_ramdisk /dev/block/by-name/boot /dev/block/by-name/ramdisk /dev/block/by-name/dtbo'" 2>&1 | Out-String)
Log "before:`n$before"

Log 'writing R1 image (36 MiB) to recovery_ramdisk ...'
$w = (& $adb -s $serial shell "su --no-pty -c 'sync; dd if=/data/local/tmp/r1-ramdisk.img of=/dev/block/by-name/recovery_ramdisk bs=1048576 conv=fsync 2>&1; sync; echo RC=\$?'" 2>&1 | Out-String)
Log "dd output: $w"

Log 'reading back partition ...'
$r = (& $adb -s $serial shell "su --no-pty -c 'dd if=/dev/block/by-name/recovery_ramdisk of=/data/local/tmp/r1-readback.img bs=1048576 2>/dev/null; sha256sum /data/local/tmp/r1-readback.img /data/local/tmp/r1-ramdisk.img'" 2>&1 | Out-String)
Log "readback:`n$r"

$after = (& $adb -s $serial shell "su --no-pty -c 'sha256sum /dev/block/by-name/recovery_ramdisk /dev/block/by-name/boot /dev/block/by-name/ramdisk /dev/block/by-name/dtbo'" 2>&1 | Out-String)
Log "after:`n$after"

if (($r -match $EXPECT_IMG) -and ($after -match $EXPECT_IMG) -and ($after -match '678e06c999c95590cd1aaca4ff0760e75a08d671b40afe9dce23e482ad9e6163') -and ($after -match '5c20e4781f701e075ab30d3f8389172435e5591579bb5971f1b29331862fddc0')) {
    Log 'STEP C PASSED: recovery_ramdisk = R1 image, boot/ramdisk unchanged'
    exit 0
} else {
    Log 'STEP C FAILED: verification mismatch; execute rollback!'
    exit 5
}
