#!/system/bin/sh
ROOT=/data/local/tmp/h7-composer-wrapper-20261114
/data/local/tmp/h7-private-mount-exec -b /data/local/tmp/h7-process-screen-render-service.so "$ROOT/lib64/librender_service.z.so"
echo "patched sha:"
sha256sum "$ROOT/lib64/librender_service.z.so"
echo "running render_service WITHOUT tracer (expect SIGTRAP if brk is live):"
timeout -k 2 8 chroot "$ROOT" /system/bin/render_service > "$ROOT/render-brk-test.log" 2>&1
rc=$?
echo "rc=$rc"
tail -3 "$ROOT/render-brk-test.log"