# Step B: verify entry into recovery mode (read-only; no partition writes).
$ErrorActionPreference = 'Continue'
$pt = 'D:\Program Files\platform-tools'
$adb = "$pt\adb.exe"
$serial = 'YOUR_DEVICE_SERIAL'
$log = 'D:\MatePad11\HarmonyOS7-DBY-W09\outputs\flash-readiness\stepB-recovery-channel.log'
function Log($msg) { $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg; Write-Host $line; Add-Content -Path $log -Value $line }
Set-Content -Path $log -Value "=== Step B recovery channel verification $(Get-Date -Format o) ==="

$bc = (& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()
Log "boot_completed before: $bc"
if ($bc -ne '1') { Log 'device not booted, abort'; exit 2 }

Log 'adb reboot recovery ...'
& $adb -s $serial reboot recovery 2>&1 | ForEach-Object { Log "adb: $_" }

$seenAdb = $null
for ($i = 0; $i -lt 45; $i++) {
    Start-Sleep -Seconds 2
    $dev = (& $adb devices 2>&1 | Out-String).Trim()
    if ($dev -match "$serial\s+device") {
        $b = (& $adb -s $serial shell getprop sys.boot_completed 2>&1 | Out-String).Trim()
        if ($b -eq '1') { $seenAdb = "Android back after $(($i+1)*2)s"; break }
        else { $seenAdb = "adb device visible (boot_completed=$b) after $(($i+1)*2)s" }
    }
    if ($i % 10 -eq 0) { Log "polling: $(($i+1)*2)s, adb='$($dev -replace "`r?`n", ' ')'" }
}
if ($seenAdb) { Log "RESULT: $seenAdb" } else { Log 'RESULT: no adb device after 90s (consistent with booting recovery/other non-Android mode)' }
Log 'Asking user what the screen shows / how to proceed.'
exit 0
