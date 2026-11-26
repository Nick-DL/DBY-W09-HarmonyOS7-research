$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent
$adb = 'D:\Program Files\platform-tools\adb.exe'
# Requires the previously staged isolated root and diagnostic-tools archive.
foreach ($entry in @(@('hilog_socket_launcher','hilog_socket_launcher'),@('hilog_writer','hilog_writer'),@('hilog_roundtrip_test.sh','hilog_roundtrip_test.sh'))) {
  & $adb push "$project\work\$($entry[0])" "/data/local/tmp/h7-stage-$($entry[0])"
  if ($LASTEXITCODE -ne 0) { throw 'push failed' }
  & $adb shell "su --no-pty -c 'cp /data/local/tmp/h7-stage-$($entry[0]) /data/local/tmp/h7-loader-test-20261107/$($entry[1]) && chmod 755 /data/local/tmp/h7-loader-test-20261107/$($entry[1])'"
  if ($LASTEXITCODE -ne 0) { throw 'stage failed' }
}
& $adb push "$project\work\hilog_proc_namespace.sh" /data/local/tmp/h7-hilog-proc-namespace.sh
$result = & $adb shell "su --no-pty -c 'timeout -k 2 40 unshare -m -n -p -f /data/local/tmp/h7-private-mount-exec /system/bin/sh /data/local/tmp/h7-hilog-proc-namespace.sh'" 2>&1
$result | Set-Content "$project\outputs\wki-donor-audit\hilog-roundtrip-latest-device.txt"
$result
$diag = & $adb shell "su --no-pty -c 'cat /data/local/tmp/h7-loader-test-20261107/data/log/hilog/hilog_diag.log'"
$diag | Set-Content "$project\outputs\wki-donor-audit\hilog-diag-device.txt"
# Success requires a reader line containing the payload, not writer exit or outer unshare status.
$found = @($result | Where-Object { "$_" -match 'DBY_H7_LOG_ROUNDTRIP_20261107' }).Count -gt 0
"roundtrip_payload_found=$found"
