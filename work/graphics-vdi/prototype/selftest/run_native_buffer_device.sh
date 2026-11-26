#!/system/bin/sh
# Run inside the project private mount, network and PID namespaces.
set -eu
r=/data/local/tmp/h7-composer-wrapper-20261114
t=/data/local/tmp/h7-param-full-test
h=/data/local/tmp/h7-private-mount-exec
mkdir -p "$r/dev" "$r/etc" "$r/system/etc" "$r/vendor/lib64"
for link in "$t/params:$r/etc/param" "$t/params:$r/system/etc/param" "$t/param-only-init-full-fixed:$r/param-only-init" "$t/composer-cxx.so:$r/vendor/lib64/libdisplay_composer_vdi_impl.z.so"; do
    "$h" -b "${link%:*}" "${link#*:}"
done
chmod 0755 "$t/native_buffer_probe"
touch "$r/native_buffer_probe" "$r/vendor/lib64/libdisplay_buffer_vdi_impl.z.so"
"$h" -b "$t/native_buffer_probe" "$r/native_buffer_probe"
"$h" -b "$t/dby-buffer-vdi.so" "$r/vendor/lib64/libdisplay_buffer_vdi_impl.z.so"
chmod 0755 "$t/hdf_devmgr_identity" "$t/hdf_devmgr"
for link in "$t/hdf_devmgr_identity:$r/hdf_devmgr_identity" "$t/hdf_devmgr:$r/system/bin/hdf_devmgr" "$t/libhdf_utils.z.so:$r/lib64/libhdf_utils.z.so"; do
    [ -e "${link#*:}" ] || touch "${link#*:}"
    "$h" -b "${link%:*}" "${link#*:}"
done
[ ! -c "$r/dev/kmsg" ] || exit 9
touch "$r/dev/kmsg"
: > "$t/hdf-developer-log.txt"
chown 5555:5555 "$t/hdf-developer-log.txt"
chmod 0660 "$t/hdf-developer-log.txt"
"$h" -b "$t/hdf-developer-log.txt" "$r/dev/kmsg"
endpoint=/dev/binderfs/h7-lab-uid5555
[ -c "$endpoint" ] && [ "$(stat -c '%t:%T' "$endpoint")" != "$(stat -Lc '%t:%T' /dev/binder)" ] && [ "$(stat -c '%u:%g' "$endpoint")" = "0:5555" ] || exit 10
restore_owner() { chown 0:5555 "$endpoint"; }
trap restore_owner EXIT
trial="$t/native-buffer-with-hdf.log"
pair_log="$t/native-buffer-pair.log"
sh "$t/run-composer-cleanup-test.sh" pair param-server 23 donor-identity > "$pair_log" 2>&1 &
pair=$!
for attempt in 1 2 3 4 5 6 7 8; do
    if [ -S "$r/dev/unix/socket/paramservice" ] &&
       strings "$r/dev/__parameters__/"*bootevent* 2>/dev/null | grep -qx 'bootevent.samgr.ready=true'; then
        break
    fi
    kill -0 "$pair"
    sleep 1
done
sleep 3
chown 3044:5555 "$endpoint"
# 5555 keeps group access, UID 3044 gets owner access only on this lab Binder.
LD_LIBRARY_PATH=/lib64:/vendor/lib64 timeout -k 2 12 chroot "$r" /composer_syscalls /hdf_devmgr_identity > "$t/hdf-developer-trace.log" 2>&1 &
hdf=$!
sleep 2
LD_LIBRARY_PATH=/lib64:/vendor/lib64 timeout -k 1 12 chroot "$r" /composer_syscalls /native_buffer_probe > "$trial" 2>&1 && rc=0 || rc=$?
echo "NATIVE_BUFFER_EXIT=$rc"
grep -E 'SURFACE_|open /dev/(binder|dev_mgr|dri|access_token_id)|TRACE final|Error loading|Error relocating' "$trial" | tail -20
wait "$hdf" && hdf_rc=0 || hdf_rc=$?
echo "HDF_EXIT=$hdf_rc"
grep -E 'TRACE open /dev/(binder|dev_mgr|hdf_kevent)|TRACE final|Error loading|Error relocating' "$t/hdf-developer-trace.log" | head -20
grep -aoE 'SAMGR: [^<[:cntrl:]]{1,170}' "$t/hdf-developer-log.txt" | tail -12
restore_owner
stat -c 'endpoint uid=%u gid=%g mode=%a' "$endpoint"
wait "$pair" && pair_rc=0 || pair_rc=$?
echo "PAIR_EXIT=$pair_rc"
grep -E 'READY|^Uid:|^Gid:' "$pair_log" | head -7
