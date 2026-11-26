#!/system/bin/sh
set -u
root=/data/local/tmp/h7-composer-wrapper-20261114
stage=/data/local/tmp/h7-buffer-chain-20261122
cp -f /data/local/tmp/h7-hilog-sink "$root/hilog_sink"
chroot "$root" /hilog_sink /dev/unix/socket 200 > "$stage/nativewindow-gpu-plain-hilog.log" 2>&1 &
sink=$!
trap 'kill "$sink" 2>/dev/null || true' EXIT
/system/bin/sh "$stage/run_rs_nativewindow_gpu_plain.sh" samgr-permission-nop-connect
