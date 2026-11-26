# Step A: verify the fastboot recovery channel (read-only; no flashing).
$ErrorActionPreference = 'Continue'
$pt = 'D:\Program Files\platform-tools'
$adb = "$pt\adb.exe"
$fb = "$pt\fastboot.exe"
$serial = 'YOUR_DEVICE_SERIAL'
$log = 'D:\MatePad11\HarmonyOS7-DBY-W09\outputs\flash-readiness\stepA-fastboot-channel.log'
function Log($msg) { $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg; Write-Host $line; Add-Content -Path $log -Value $line }

Set-Content -Path $log -Value "=== Step A fastboot channel verification $(Get-Date -Format o) ==="
Log "adb before: $(& $adb devices | Out-String)"

Log 'rebooting to bootloader...'
& $adb -s $serial reboot bootloader 2>&1 | ForEach-Object { Log "adb: $_" }

$found = $false
for ($i = 0; $i -lt 60; $i++) {
    Start-Sleep -Seconds 2
    $out = & $fb devices 2>&1 | Out-String
    if ($out -match $serial -or $out -match '\tfastboot' -or $out -match '\sfastboot') {
        Log "fastboot device detected after $($i*2)s:`n$out"
        $found = $true
        break
    }
    if ($i % 5 -eq 0) { Log "waiting for fastboot... $(($i+1)*2)s ($($out.Trim()))" }
}
if (-not $found) {
    Log 'FASTBOOT NOT DETECTED within 120s. Leaving device as is; user may need to long-press power.'
    exit 3
}

Log '--- fastboot getvar (selected read-only vars) ---'
foreach ($v in @('product', 'serialno', 'current-slot', 'unlocked', 'secure', 'off-mode-charge', 'battery-voltage', 'version-baseband', 'version-bootloader', 'hw-revision')) {
    $r = & $fb -s $serial getvar $v 2>&1 | Out-String
    Log "getvar $v => $($r.Trim())"
}
Log '--- fastboot getvar all (first 120 lines) ---'
$all = & $fb -s $serial getvar all 2>&1 | Out-String
$lines = $all -split "`r?`n"
$lines | Select-Object -First 120 | ForEach-Object { Log "  $_" }
Tee-Object -InputObject $all -FilePath ($log -replace '\.log$', '-getvar-all.txt') | Out-Null

Log 'rebooting back to system...'
& $fb -s $serial reboot 2>&1 | ForEach-Object { Log "fastboot reboot: $_" }

Log 'waiting for Android to come back...'
$ok = $false
for ($i = 0; $i -lt 90; $i++) {
    Start-Sleep -Seconds 2
    $dev = & $adb devices 2>&1 | Out-String
    if ($dev -match "$serial\s+device") {
        $bc = & $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String
        if ($bc.Trim() -eq '1') { Log "Android booted after ~$($i*2)s (boot_completed=1)"; $ok = $true; break }
    }
    if ($i % 10 -eq 0) { Log "still waiting for Android... $(($i+1)*2)s" }
}
if (-not $ok) { Log 'WARNING: Android did not report boot_completed=1 within 180s'; exit 4 }
Log 'STEP A PASSED: fastboot channel works and device booted back to Android'
exit 0
