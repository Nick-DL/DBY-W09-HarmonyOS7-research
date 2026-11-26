#!/system/bin/sh
set -u
root=/data/local/tmp/h7-composer-wrapper-20261114
stage=/data/local/tmp/h7-buffer-chain-20261122
cp -f /data/local/tmp/h7-hilog-sink "$root/hilog_sink"
chroot "$root" /hilog_sink /dev/unix/socket 200 > /data/local/tmp/h7-window-service-audit-20261122/window-direct-hilog.log 2>&1 &
sink=$!
trap 'kill "$sink" 2>/dev/null || true' EXIT
/system/bin/sh /data/local/tmp/h7-window-service-audit-20261122/run_window_direct_device.sh samgr-permission-nop-connect
