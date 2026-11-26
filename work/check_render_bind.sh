#!/system/bin/sh
ROOT=/data/local/tmp/h7-composer-wrapper-20261114
/data/local/tmp/h7-private-mount-exec -b /data/local/tmp/h7-process-screen-render-service.so "$ROOT/lib64/librender_service.z.so"
echo "after bind:"
sha256sum "$ROOT/lib64/librender_service.z.so"
echo "source:"
sha256sum /data/local/tmp/h7-process-screen-render-service.so