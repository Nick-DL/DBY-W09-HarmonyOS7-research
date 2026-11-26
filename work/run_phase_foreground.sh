#!/system/bin/sh
# Run one lab phase in the foreground inside the already-created namespace.
# The capture script's background invocation of unshare fails intermittently on
# this device; running it in the foreground from a fresh su session is stable.
set -u
ROOT=/data/local/tmp/h7-composer-wrapper-20261114
PHASE=${1:-samgr-get-step}
cp -f /data/local/tmp/h7-hilog-sink "$ROOT/hilog_sink" 2>/dev/null || true
chroot "$ROOT" /hilog_sink /dev/unix/socket 200 &
sink=$!
/system/bin/sh /data/local/tmp/run_samgr_permission_device.sh "$PHASE"
kill "$sink" 2>/dev/null || true