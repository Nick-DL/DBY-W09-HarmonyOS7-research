$ErrorActionPreference='Stop'
$project=Split-Path $PSScriptRoot -Parent
$adb='D:\Program Files\platform-tools\adb.exe'
& $adb push "$project\work\gpu-tools.tar" /data/local/tmp/h7-gpu-tools.tar
if ($LASTEXITCODE -ne 0) { throw 'push dependency archive failed' }
& $adb shell "su --no-pty -c 'tar -xf /data/local/tmp/h7-gpu-tools.tar -C /data/local/tmp/h7-loader-test-20261107 && mkdir -p /data/local/tmp/h7-loader-test-20261107/vendor/lib64/chipsetsdk'"
if ($LASTEXITCODE -ne 0) { throw 'dependency staging failed' }
foreach($name in @('libEGL_impl.so','libGLESv2_impl.so','libgallium-26.1.0-devel.so')) {
 & $adb push "$project\work\mesa-reference\$name" "/data/local/tmp/h7-$name"
 if($LASTEXITCODE -ne 0){throw 'push Mesa library failed'}
 & $adb shell "su --no-pty -c 'cp /data/local/tmp/h7-$name /data/local/tmp/h7-loader-test-20261107/vendor/lib64/chipsetsdk/$name'"
 if($LASTEXITCODE -ne 0){throw 'stage Mesa library failed'}
}
& $adb push "$project\work\dby_gpu_probe" /data/local/tmp/h7-gpu-probe
& $adb push "$project\work\gpu_probe_namespace.sh" /data/local/tmp/h7-gpu-probe-namespace.sh
& $adb shell "su --no-pty -c 'cp /data/local/tmp/h7-gpu-probe /data/local/tmp/h7-loader-test-20261107/dby_gpu_probe && chmod 755 /data/local/tmp/h7-loader-test-20261107/dby_gpu_probe'"
if($LASTEXITCODE -ne 0){throw 'stage probe failed'}
$result=& $adb shell "su --no-pty -c 'timeout -k 2 20 unshare -m -n -p -f /data/local/tmp/h7-private-mount-exec /system/bin/sh /data/local/tmp/h7-gpu-probe-namespace.sh'" 2>&1
$result | Set-Content "$project\outputs\wki-donor-audit\gpu-offscreen-device.txt"
$result
