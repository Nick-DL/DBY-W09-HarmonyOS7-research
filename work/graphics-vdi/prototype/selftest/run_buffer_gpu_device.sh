#!/system/bin/sh
# Invoke in the project private mount, PID and network namespaces.
set -eu
r=/data/local/tmp/h7-loader-test-20261107
t=/data/local/tmp/h7-param-full-test
h=/data/local/tmp/h7-private-mount-exec
mkdir -p "$r/dev/dri" "$r/proc"
for node in kgsl-3d0 ion urandom random null zero dri/card0; do
    if [ -e "/dev/$node" ]; then
        touch "$r/dev/$node"
        "$h" -b "/dev/$node" "$r/dev/$node"
    fi
done
chmod 0755 "$t/buffer_gpu_probe"
for file in buffer_gpu_probe dby-buffer-vdi.so; do
    touch "$r/$file"
    "$h" -b "$t/$file" "$r/$file"
done
p=/data/local/tmp/h7-composer-wrapper-20261114
mkdir -p "$r/h7-allocator-probe" "$r/h7-allocator-deps"
"$h" -b "$p/lib64" "$r/h7-allocator-deps"
touch "$r/h7-allocator-probe/liballocator_service_1.0.z.so" "$r/h7-allocator-probe/libdisplay_buffer_vdi_impl.z.so"
"$h" -b "$t/liballocator_service_1.0.z.so" "$r/h7-allocator-probe/liballocator_service_1.0.z.so"
"$h" -b "$t/dby-buffer-vdi.so" "$r/h7-allocator-probe/libdisplay_buffer_vdi_impl.z.so"
mount -t proc -o ro,nosuid,nodev,noexec proc "$r/proc"
export LD_LIBRARY_PATH=/h7-allocator-probe:/vendor/lib64/chipsetsdk:/lib64:/h7-allocator-deps
unset DBY_PREFAULT FD_MESA_DEBUG
export DBY_DONOR_ALLOCATOR=1
timeout -k 2 18 chroot "$r" /buffer_gpu_probe > "$t/buffer-donor-allocator.log" 2>&1 && rc=0 || rc=$?
grep -E '^(DONOR|VDI|EGL=|EGL_IMPORT|GPU|DMA|DRM|BUFFER)|Error relocating|Error loading' "$t/buffer-donor-allocator.log" | tail -24
exit "$rc"
