#!/system/bin/sh
set -u
root=/data/local/tmp/h7-composer-wrapper-20261114
out=/data/local/tmp/h7-ability-service-audit-20261122
cp -f /data/local/tmp/h7-hilog-sink "$root/hilog_sink"
chroot "$root" /hilog_sink /dev/unix/socket 90 > "$out/access-contexts-hilog.log" 2>&1 &
sink=$!
trap 'kill "$sink" 2>/dev/null || true' EXIT
/system/bin/sh "$out/run_access_token_contexts_device.sh" samgr-permission-nop-connect
