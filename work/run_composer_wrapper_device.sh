#!/system/bin/sh
set -eu
root=/data/local/tmp/h7-composer-wrapper-20261114
helper=/data/local/tmp/h7-private-mount-exec
mkdir -p "$root/dev"
for name in ashmem null urandom random; do
    touch "$root/dev/$name"
    "$helper" -b "/dev/$name" "$root/dev/$name"
done
export LD_LIBRARY_PATH=/lib64:/vendor/lib64
if [ "${1:-}" = param-trace ]; then
    mkdir -p "$root/dev/unix/socket" "$root/proc"
    mount -t proc -o ro,nosuid,nodev,noexec proc "$root/proc"
    exec chroot "$root" /composer_syscalls /param-only-init
fi
if [ "${1:-}" = samgr ]; then
    mkdir -p "$root/proc"
    mount -t proc -o ro,nosuid,nodev,noexec proc "$root/proc"
    endpoint=/dev/binderfs/h7-lab-dedicated
    [ -c "$endpoint" ]
    [ "$(stat -c '%t:%T' "$endpoint")" != "$(stat -Lc '%t:%T' /dev/binder)" ]
    touch "$root/dev/binder"
    "$helper" -b "$endpoint" "$root/dev/binder"
    exec chroot "$root" /composer_syscalls /system/bin/samgr
fi
if [ "${1:-}" = hotplug ] || [ "${2:-}" = drm-discovery ] || [ "${1:-}" = pair ]; then
    mkdir -p "$root/dev/dri"
    touch "$root/dev/dri/card0"
    "$helper" -b /dev/dri/card0 "$root/dev/dri/card0"
    if [ "${1:-}" = hotplug ]; then
        exec chroot "$root" /composer_hotplug_probe
    fi
fi
if [ "${1:-}" = pair ]; then
    endpoint=/dev/binderfs/h7-lab-dedicated
    if [ "${4:-}" = donor-identity ]; then
        endpoint=/dev/binderfs/h7-lab-uid5555
    fi
    [ -c "$endpoint" ]
    [ "$(stat -c '%t:%T' "$endpoint")" != "$(stat -Lc '%t:%T' /dev/binder)" ]
    touch "$root/dev/binder"
    "$helper" -b "$endpoint" "$root/dev/binder"
    mkdir -p "$root/proc"
    mount -t proc -o ro,nosuid,nodev,noexec proc "$root/proc"
    param_pid=
    samgr=
    restore_input_endpoint=
    cleanup_pair() {
        if [ -n "$restore_input_endpoint" ]; then
            chown 0:5555 "$endpoint"
        fi
        for pid in "$samgr" "$param_pid"; do
            [ -n "$pid" ] || continue
            kill -KILL "$pid" 2>/dev/null || true
            wait "$pid" 2>/dev/null || true
        done
    }
    trap cleanup_pair EXIT
    if [ "${2:-}" = param-server ] || [ "${2:-}" = trace-samgr-ready ]; then
        mkdir -p "$root/dev/unix/socket"
        # A previous parameter workspace cannot initialize a new server.
        if [ -d "$root/dev/__parameters__" ]; then
            backup=$(mktemp -d "$root/param-workspace.XXXXXX")
            mv "$root/dev/__parameters__" "$backup/"
        fi
        if [ -S "$root/dev/unix/socket/paramservice" ]; then
            rm "$root/dev/unix/socket/paramservice"
        fi
        chroot "$root" /param-only-init > "$root/param-pair.log" 2>&1 &
        param_pid=$!
        for attempt in 1 2 3 4 5; do
            [ -S "$root/dev/unix/socket/paramservice" ] && break
            kill -0 "$param_pid" || break
            sleep 1
        done
        kill -0 "$param_pid"
        [ -S "$root/dev/unix/socket/paramservice" ]
        echo PARAM_SERVER_SOCKET_READY
    fi
    if [ "${2:-}" = trace-samgr-ready ]; then
        if [ "${4:-}" = donor-identity ]; then
            chgrp 5555 "$endpoint"
            chmod 0660 "$endpoint"
            timeout -k 2 14 chroot "$root" /composer_syscalls /h7_samgr_identity probe
            exit $?
        fi
        timeout -k 2 14 chroot "$root" /composer_syscalls /samgr-ready-probe
        exit $?
    fi
    if [ "${4:-}" = donor-identity ]; then
        mkdir -p "$root/data/samgr"
        chown 5555:5555 "$root/data/samgr"
        chmod 0740 "$root/data/samgr"
        chgrp 5555 "$endpoint"
        chmod 0660 "$endpoint"
        samgr_command=/h7_samgr_identity
    else
        samgr_command=/system/bin/samgr
    fi
    if [ "${5:-}" = samgr-manager ]; then
        chroot "$root" /composer_syscalls "$samgr_command" > "$root/samgr-pair.log" 2>&1 &
    else
        chroot "$root" "$samgr_command" > "$root/samgr-pair.log" 2>&1 &
    fi
    samgr=$!
    sleep 2
    kill -0 "$samgr"
    if [ "${5:-}" = samgr-manager ]; then
        sleep 3
        grep -E 'TRACE nr=29|TRACE open /dev/binder|final wait_status' "$root/samgr-pair.log" | head -16
        exit 0
    fi
    if [ "${4:-}" = donor-identity ]; then
        grep -E '^(Uid|Gid|Groups):' "$root/proc/$samgr/status"
        grep -qE '^Uid:[[:space:]]+5555[[:space:]]' "$root/proc/$samgr/status"
    fi
    if [ "${5:-}" = input-startup ]; then
        timeout -k 2 "${3:-22}" chroot "$root" /composer_syscalls \
            /system/bin/sa_main /system/profile/multimodalinput.json
        exit $?
    fi
    if [ "${5:-}" = input-native ]; then
        chown 6696:5555 "$endpoint"
        restore_input_endpoint=1
        timeout -k 2 "${3:-22}" chroot "$root" /composer_syscalls /h7_samgr_identity input
        exit $?
    fi
    timeout -k 2 "${3:-22}" chroot "$root" /composer_syscalls /system/bin/render_service
    exit $?
fi
if [ "${1:-}" = render ]; then
    mkdir -p "$root/proc"
    mount -t proc -o ro,nosuid,nodev,noexec proc "$root/proc"
    if [ "${2:-}" = params ]; then
        chroot "$root" /param_workspace_probe
    fi
    if [ "${2:-}" = direct ]; then
        exec chroot "$root" /system/bin/render_service
    fi
    exec chroot "$root" /composer_syscalls /system/bin/render_service
fi
if [ "${1:-}" = trace ]; then
    exec chroot "$root" /composer_syscalls /composer_wrapper_probe \
        "${2:-/lib64/libdisplay_composer_hdi_impl_1.5.z.so}"
fi
exec chroot "$root" /composer_wrapper_probe \
    /lib64/libdisplay_composer_hdi_impl_1.5.z.so
