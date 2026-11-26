param([string]$Patched = "D:\MatePad11\HarmonyOS7-DBY-W09\outputs\kernel-h7-port\kernel-candidate\recovery-patched-kernel.img",
      [string]$TestImage = "D:\MatePad11\HarmonyOS7-DBY-W09\work\harness-v2\build\ds74\recovery_ramdisk-harness-ds74.img",
      [string]$Tag = "ds74")
$ErrorActionPreference = "Continue"
$adb = "D:\Program Files\platform-tools\adb.exe"
$serial = "YOUR_DEVICE_SERIAL"
$expectedKernel = "4c7cf2a7eb6820c9f15cb01b44b5cb73033ff1f8cccc708f53ff20aa00b3160a"

function Sh($cmd) { & $adb -s $serial shell $cmd 2>&1 }
function Su($cmd) { & $adb -s $serial shell "su --no-pty -c '$cmd'" 2>&1 }

Write-Host "[1] push patched recovery kernel image"
& $adb -s $serial push $Patched /data/local/tmp/recovery-patched.img 2>&1 | Select-Object -Last 1
Write-Host "[2] verify pushed hash"
$h = Su "sha256sum /data/local/tmp/recovery-patched.img"
Write-Host ($h -join " ")
if (($h -join " ") -notmatch $expectedKernel) { Write-Host "HASH MISMATCH - ABORT"; exit 1 }

Write-Host "[3] dd patched image to recovery partition"
$dd = Su "dd if=/data/local/tmp/recovery-patched.img of=/dev/block/by-name/recovery bs=1048576 conv=fsync; sync; sha256sum /dev/block/by-name/recovery"
Write-Host ($dd -join " ")
if (($dd -join " ") -notmatch $expectedKernel) { Write-Host "READBACK MISMATCH - ABORT"; exit 1 }
Write-Host "PATCHED KERNEL ON RECOVERY PARTITION OK"

Write-Host "[4] flash test ramdisk + boot recovery via runner"
& "D:\MatePad11\HarmonyOS7-DBY-W09\work\flash-session\run_recovery_test.ps1" -Image $TestImage -Tag $Tag 2>&1 | Select-String -Pattern 'RESULT|TIMEOUT|SELF-HEAL|hash=|write recovery_ramdisk|readback' | Out-String -Width 200

Write-Host "[5] restore BOTH stock recovery image and stock recovery_ramdisk"
& "D:\MatePad11\HarmonyOS7-DBY-W09\work\flash-session\restore_recovery.ps1" 2>&1 | Select-String -Pattern 'BASELINE|expected|mismatch|restore' | Out-String -Width 200
Write-Host "DONE"
