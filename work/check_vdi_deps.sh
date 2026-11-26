#!/system/bin/sh
ROOT=/data/local/tmp/h7-composer-wrapper-20261114
for lib in libosalbase.z.so libproperty.z.so libgralloc_priv.z.so libhitrace_meter.so libsync_fence.z.so libipc_single.z.so libffrt.so libjsoncpp.z.so; do
    found=""
    for dir in "$ROOT/lib64" "$ROOT/vendor/lib64" "$ROOT/system/lib64"; do
        if [ -f "$dir/$lib" ]; then
            found="$found $dir"
        fi
    done
    echo "$lib:$found"
done