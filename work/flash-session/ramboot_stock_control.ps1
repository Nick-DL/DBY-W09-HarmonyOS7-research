# Test whether `fastboot boot` accepts a stock (signed) boot image.
$ErrorActionPreference = 'Continue'
$pt = 'D:\Program Files\platform-tools'
$adb = "$pt\adb.exe"; $fb = "$pt\fastboot.exe"
$serial = 'YOUR_DEVICE_SERIAL'
$proj = 'D:\MatePad11\HarmonyOS7-DBY-W09'
$stock = 'D:\MatePad11\DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW\images\boot.img'
$log = "$proj\outputs\flash-readiness\ramboot-stock-control.log"
function Log($msg) { $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg; Write-Host $line; Add-Content -Path $log -Value $line }
Set-Content -Path $log -Value "=== RAM boot stock control $(Get-Date -Format o) ==="
Log "stock boot sha: $((Get-FileHash $stock).Hash.ToLower()) size $((Get-Item $stock).Length)"
if (((& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()) -ne '1') { Log 'ABORT not in Android'; exit 2 }
& $adb -s $serial reboot bootloader 2>&1 | Out-Null
for ($i = 0; $i -lt 60; $i++) { Start-Sleep -Seconds 2; if ((& $fb devices 2>&1 | Out-String) -match $serial) { break } }
Log 'fastboot detected; booting stock boot.img from RAM ...'
$out = (& $fb -s $serial boot $stock 2>&1 | Out-String)
Log "output:`n$out"
if ($out -match 'FAILED|error:|Load Error') {
    Log 'STOCK IMAGE ALSO REJECTED -> fastboot boot command not usable'
    & $fb -s $serial reboot 2>&1 | Out-Null
    for ($i = 0; $i -lt 120; $i++) { Start-Sleep -Seconds 3; if (((& $adb devices 2>&1 | Out-String) -match "$serial\s+device") -and (((& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()) -eq '1')) { Log 'Android back'; break } }
    exit 10
}
Log 'STOCK IMAGE ACCEPTED -> boot command works, custom image failed authentication'
# stock boot.img ramdisk has no /init -> kernel panic -> device resets; wait for Android
$start = Get-Date
for ($i = 0; $i -lt 100; $i++) {
    Start-Sleep -Seconds 3
    if ((& $fb devices 2>&1 | Out-String) -match $serial) { Log 'device in fastboot'; & $fb -s $serial reboot 2>&1 | Out-Null }
    if (((& $adb devices 2>&1 | Out-String) -match "$serial\s+device") -and (((& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()) -eq '1')) { Log "Android back after $([int]((Get-Date)-$start).TotalSeconds)s"; break }
}
exit 0
