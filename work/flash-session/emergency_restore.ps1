# Emergency restore: from fastboot, restore stock recovery_ramdisk and clear BCB.
$ErrorActionPreference = 'Continue'
$pt = 'D:\Program Files\platform-tools'
$adb = "$pt\adb.exe"
$fb = "$pt\fastboot.exe"
$serial = 'YOUR_DEVICE_SERIAL'
$proj = 'D:\MatePad11\HarmonyOS7-DBY-W09'
$base = "$proj\outputs\baseline-20261107"
$fsdir = "$proj\work\flash-session"
$log = "$proj\outputs\flash-readiness\emergency-restore.log"
function Log($msg) { $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg; Write-Host $line; Add-Content -Path $log -Value $line }
Set-Content -Path $log -Value "=== Emergency restore $(Get-Date -Format o) ==="

# create a zeroed misc image (2 MiB, exactly the misc partition size) to clear BCB
$zero = "$fsdir\misc-zero-2MiB.img"
if (-not (Test-Path $zero)) {
    $bytes = New-Object byte[] (2 * 1024 * 1024)
    [System.IO.File]::WriteAllBytes($zero, $bytes)
}
Log "zero misc image: $((Get-FileHash $zero).Hash.ToLower())"

$stock = "$base\recovery_ramdisk.img"
Log "stock recovery_ramdisk image: $((Get-FileHash $stock).Hash.ToLower())"

$found = $false
for ($i = 0; $i -lt 90; $i++) {
    $out = (& $fb devices 2>&1 | Out-String)
    if ($out -match $serial) { Log "fastboot device present"; $found = $true; break }
    if ($i % 10 -eq 0) { Log "waiting for fastboot... $(($i+1)*2)s" }
    Start-Sleep -Seconds 2
}
if (-not $found) { Log 'no fastboot device; ask user to force off and hold key combo'; exit 2 }

Log 'restoring stock recovery_ramdisk ...'
$r = (& $fb -s $serial flash recovery_ramdisk $stock 2>&1 | Out-String)
Log $r
if ($r -notmatch 'OKAY|Finished') { Log 'FLASH FAILED'; }

Log 'clearing BCB by writing zeroed misc ...'
$r2 = (& $fb -s $serial flash misc $zero 2>&1 | Out-String)
Log $r2

Log 'rebooting to system ...'
& $fb -s $serial reboot 2>&1 | ForEach-Object { Log "fastboot: $_" }

$ok = $false
for ($i = 0; $i -lt 120; $i++) {
    Start-Sleep -Seconds 3
    $dev = (& $adb devices 2>&1 | Out-String)
    if ($dev -match "$serial\s+device") {
        $bc = (& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()
        if ($bc -eq '1') { Log "Android booted after $([int]($i*3))s"; $ok = $true; break }
    }
    if ($i % 20 -eq 0) { Log "waiting for Android... $([int]($i*3))s" }
}
if ($ok) {
    Log '--- post-restore hashes ---'
    Log (& $adb -s $serial shell "su --no-pty -c 'sha256sum /dev/block/by-name/recovery_ramdisk /dev/block/by-name/boot /dev/block/by-name/ramdisk /dev/block/by-name/dtbo'" 2>&1 | Out-String)
    Log 'EMERGENCY RESTORE COMPLETE'
    exit 0
} else {
    Log 'Android did not come back; report to user.'
    exit 4
}
