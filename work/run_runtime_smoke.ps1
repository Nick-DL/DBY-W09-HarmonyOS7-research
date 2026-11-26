$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent
$adb = 'D:\Program Files\platform-tools\adb.exe'
& $adb push "$project\work\runtime_smoke" /data/local/tmp/h7-runtime-smoke
if ($LASTEXITCODE -ne 0) { throw 'push failed' }
& $adb shell "su --no-pty -c 'cp /data/local/tmp/h7-runtime-smoke /data/local/tmp/h7-loader-test-20261107/runtime_smoke && chmod 755 /data/local/tmp/h7-loader-test-20261107/runtime_smoke'"
if ($LASTEXITCODE -ne 0) { throw 'stage failed' }
$result = & $adb shell "su --no-pty -c 'timeout 20 unshare -m -n chroot /data/local/tmp/h7-loader-test-20261107 /runtime_smoke'" 2>&1
$code = $LASTEXITCODE
$result | Set-Content "$project\outputs\wki-donor-audit\runtime-smoke-device.txt"
"exit_code=$code" | Add-Content "$project\outputs\wki-donor-audit\runtime-smoke-device.txt"
$result
"exit_code=$code"
