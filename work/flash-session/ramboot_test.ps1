# RAM-boot test: fastboot boot K0 image (no partition writes).
$ErrorActionPreference = 'Continue'
$pt = 'D:\Program Files\platform-tools'
$adb = "$pt\adb.exe"
$fb = "$pt\fastboot.exe"
$serial = 'YOUR_DEVICE_SERIAL'
$proj = 'D:\MatePad11\HarmonyOS7-DBY-W09'
$img = "$proj\outputs\candidate-ramboot-k0\ramboot-k0.img"
$log = "$proj\outputs\flash-readiness\ramboot-k0-test.log"
function Log($msg) { $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg; Write-Host $line; Add-Content -Path $log -Value $line }
Set-Content -Path $log -Value "=== RAM boot K0 test $(Get-Date -Format o) ==="

$bc = (& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()
Log "boot_completed before: $bc"
if ($bc -ne '1') { Log 'ABORT: not in Android'; exit 2 }

Log 'adb reboot bootloader ...'
& $adb -s $serial reboot bootloader 2>&1 | Out-Null
$found = $false
for ($i = 0; $i -lt 60; $i++) {
    Start-Sleep -Seconds 2
    if ((& $fb devices 2>&1 | Out-String) -match $serial) { $found = $true; break }
}
if (-not $found) { Log 'ABORT: fastboot not detected'; exit 3 }
Log 'fastboot detected'

Log 'fastboot boot RAM image ...'
$out = (& $fb -s $serial boot $img 2>&1 | Out-String)
Log "fastboot boot output:`n$out"
if ($out -match 'FAILED|error|unknown|not support|Invalid') {
    Log 'RAM BOOT REJECTED by bootloader; rebooting back'
    & $fb -s $serial reboot 2>&1 | Out-Null
    $ok = $false
    for ($i = 0; $i -lt 120; $i++) {
        Start-Sleep -Seconds 3
        if (((& $adb devices 2>&1 | Out-String) -match "$serial\s+device") -and (((& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()) -eq '1')) { $ok = $true; break }
    }
    Log "back to Android: $ok"
    exit 10
}

# boot accepted: wait for the device to come back (our initrd/deadman reboots it)
Log 'boot accepted; waiting for device to return (Android or fastboot) ...'
$start = Get-Date
$result = 'timeout'
while (((Get-Date) - $start).TotalSeconds -lt 330) {
    Start-Sleep -Seconds 3
    if ((& $fb devices 2>&1 | Out-String) -match $serial) { $result = 'fastboot'; break }
    if ((& $adb devices 2>&1 | Out-String) -match "$serial\s+device") {
        if (((& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()) -eq '1') { $result = 'android'; break }
    }
}
Log "RESULT: $result after $([int]((Get-Date)-$start).TotalSeconds)s"
if ($result -eq 'fastboot') { & $fb -s $serial reboot 2>&1 | Out-Null }
if ($result -eq 'android') {
    Log '--- collect logs ---'
    Log (& $adb -s $serial shell "su --no-pty -c 'ls -l /cache/h7-bringup/ 2>&1; echo ---; cat /cache/h7-bringup/h7-firststage.log 2>/dev/null | strings | head -40'" 2>&1 | Out-String)
}
exit 0
