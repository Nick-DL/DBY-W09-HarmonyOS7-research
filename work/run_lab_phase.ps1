# Drive one lab phase until a fresh run actually starts.
# The device intermittently refuses unshare(-m) for minutes after a run, so the
# controller probes the window and retries from fresh su sessions.
param(
    [string]$Phase = "samgr-permission-nop-connect",
    [int]$Attempts = 10,
    [int]$SleepSeconds = 40,
    [string]$Log = "D:\MatePad11\HarmonyOS7-DBY-W09\work\run_lab_phase.log"
)
$adb = 'D:\Program Files\platform-tools\adb.exe'
function Log($text) { Add-Content -Path $Log -Value $text }
Log "start phase=$Phase $(Get-Date -Format o)"
for ($i = 1; $i -le $Attempts; $i++) {
    $probe = (& $adb shell 'su --no-pty -c "unshare -m -f /system/bin/true; echo probe=$?"') -join ' '
    Log "attempt $i probe: $probe"
    if ($probe -notmatch 'probe=0') {
        Start-Sleep -Seconds $SleepSeconds
        continue
    }
    & $adb shell "su --no-pty -c `"rm -f /data/local/tmp/h7cap/run.out; unshare -m -f /data/local/tmp/h7-private-mount-exec /system/bin/sh /data/local/tmp/run_phase_foreground.sh $Phase > /data/local/tmp/h7cap/run.out 2>&1; echo rc=`$?`"" | Out-Null
    $head = (& $adb shell 'su --no-pty -c "head -1 /data/local/tmp/h7cap/run.out"') -join ' '
    Log "attempt $i result: $head"
    if ($head -notmatch 'unshare: Operation not permitted') {
        Log "RUN_OK attempt=$i $(Get-Date -Format o)"
        exit 0
    }
    Start-Sleep -Seconds $SleepSeconds
}
Log "RUN_FAILED $(Get-Date -Format o)"
exit 1