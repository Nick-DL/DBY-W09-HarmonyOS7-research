# Retry one lab run until the namespace actually starts (out file has content).
param(
    [string]$Phase = "samgr-permission-nop-connect",
    [string]$OutFile = "c.out",
    [int]$Attempts = 12,
    [int]$SleepSeconds = 60,
    [string]$Log = "D:\MatePad11\HarmonyOS7-DBY-W09\work\run_lab2.log"
)
$adb = 'D:\Program Files\platform-tools\adb.exe'
function Log($text) { Add-Content -Path $Log -Value $text }
Log "start $(Get-Date -Format o)"
for ($i = 1; $i -le $Attempts; $i++) {
    & $adb shell "su --no-pty -c `"unshare -m -f /data/local/tmp/h7-private-mount-exec /system/bin/sh /data/local/tmp/run_phase_foreground.sh $Phase > /data/local/tmp/h7cap/$OutFile 2> /data/local/tmp/h7cap/$OutFile.err; echo rc=`$?`"" | Out-Null
    $lines = (& $adb shell "su --no-pty -c `"wc -l < /data/local/tmp/h7cap/$OutFile`"") -join ' '
    Log "attempt $i lines: $lines"
    if ([int]($lines.Trim()) -gt 5) {
        Log "RUN_OK $(Get-Date -Format o)"
        exit 0
    }
    Start-Sleep -Seconds $SleepSeconds
}
Log "RUN_FAILED $(Get-Date -Format o)"
exit 1