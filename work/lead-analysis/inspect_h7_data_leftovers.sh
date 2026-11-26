#!/system/bin/sh
# Inspect real /data for H7 artifacts left by the ds runs (timestamps ~12:00).
echo "=== /data/log ==="
ls -la /data/log 2>&1 | head -30
echo "=== /data/log/hilog ==="
ls -la /data/log/hilog 2>&1 | head -10
echo "=== /data/log/faultlog ==="
ls -laR /data/log/faultlog 2>&1 | head -40
echo "=== newest files under /data/log ==="
find /data/log -type f -newermt "2026-11-08 11:30" 2>/dev/null | head -40
echo "=== /data/service ==="
ls -la /data/service 2>&1 | head -10
echo "=== /data/ohos_data ==="
ls -la /data/ohos_data 2>&1 | head -10
echo "=== /data/system 头部 ==="
ls -la /data/system 2>&1 | head -10
echo "=== /data/log root newest ==="
find /data -maxdepth 2 -newermt "2026-11-08 11:30" -type f 2>/dev/null | head -40
