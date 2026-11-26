# Poll for device after K1 restore (adb or fastboot), print state.
$adb = 'D:\Program Files\platform-tools\adb.exe'
$fb = 'D:\Program Files\platform-tools\fastboot.exe'
$serial = 'YOUR_DEVICE_SERIAL'
for ($i = 0; $i -lt 60; $i++) {
    $adv = (& $adb devices 2>&1 | Out-String)
    if ($adv -match $serial) { Write-Host "ADB FOUND after $($i*3)s"; break }
    $fbv = (& $fb devices 2>&1 | Out-String)
    if ($fbv -match $serial) { Write-Host "FASTBOOT FOUND after $($i*3)s"; break }
    if ($i % 10 -eq 0) { Write-Host "waiting $($i*3)s ..." }
    Start-Sleep -Seconds 3
}
Write-Host '=== adb devices ==='
& $adb devices -l
Write-Host '=== fastboot devices ==='
& $fb devices
$bc = (& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()
Write-Host "boot_completed=$bc"
