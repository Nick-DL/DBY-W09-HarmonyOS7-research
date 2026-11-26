#!/system/bin/sh
# Run in a new private mount namespace using the existing Binder node.
set -eu
root=/data/local/tmp/h7-composer-wrapper-20261114
stage=/data/local/tmp/h7-buffer-chain-20261122
helper=/data/local/tmp/h7-private-mount-exec
mode=${1:-mapper}
case "$mode" in
    baseline) vendor="$stage/vendor-baseline" ;;
    mapper) vendor="$stage/vendor" ;;
    local) vendor="$stage/vendor-local" ;;
 import) vendor="$stage/vendor-import" ;;
    *) exit 2 ;;
esac
endpoint=/dev/binderfs/h7-lab-token-20261121-2
[ -c "$endpoint" ]
[ "$(stat -c '%t:%T' "$endpoint")" = "1e4:6" ]
[ -s "$stage/native_buffer_probe" ]
[ -s "$root/lib64/libsurface.z.so" ]
mkdir -p "$root/buffer-chain-audit" "$root/dev/dri"
"$helper" -b "$stage" "$root/buffer-chain-audit"
"$helper" -b "$vendor" "$root/vendor"
for node in null zero random urandom; do
    [ -e "$root/dev/$node" ] || touch "$root/dev/$node"
    "$helper" -b "/dev/$node" "$root/dev/$node"
done
"$helper" -b "$endpoint" "$root/dev/binder"
"$helper" -b /dev/dri/card0 "$root/dev/dri/card0"
"$helper" -b $stage/composer_syscalls.libraries "$root/composer_syscalls"
echo "MODE=$mode"
stat -c 'BINDER=%t:%T' "$root/dev/binder"
export LD_LIBRARY_PATH=/vendor/lib64/passthrough:/vendor/lib64:/lib64
mkdir -p "$root/vendor/lib64/chipsetsdk"
"$helper" -b /data/local/tmp/h7-loader-test-20261107/vendor/lib64/chipsetsdk "$root/vendor/lib64/chipsetsdk"
for node in kgsl-3d0 ion; do
    [ -e "$root/dev/$node" ] || touch "$root/dev/$node"
    "$helper" -b "/dev/$node" "$root/dev/$node"
done
mount -t proc -o ro,nosuid,nodev,noexec proc "$root/proc"
export LD_LIBRARY_PATH=/vendor/lib64/passthrough:/vendor/lib64/chipsetsdk:/vendor/lib64:/lib64
mkdir -p "$root/mesa-deps"
"$helper" -b /data/local/tmp/h7-loader-test-20261107/lib64 "$root/mesa-deps"
export LD_LIBRARY_PATH="$LD_LIBRARY_PATH:/mesa-deps"
for program in egl_chain_probe; do
    log="$stage/$program.deps.trace.log"
    timeout -k 2 45 chroot "$root" /composer_syscalls "/buffer-chain-audit/$program" > "$log" 2>&1 && rc=0 || rc=$?
    echo "PREFLIGHT=$program EXIT=$rc"
    grep -E '^SURFACE_|^EGL_CHAIN|^VDI_|Error loading|Error relocating|TRACE final' "$log" | tail -40 || true
done
