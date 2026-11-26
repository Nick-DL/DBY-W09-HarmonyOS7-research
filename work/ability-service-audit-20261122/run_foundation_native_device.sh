#!/system/bin/sh
# Run inside the project's private mount namespace; PID/network are shared.
# The target root is disposable; no device partition is modified.
set -eu

root=/data/local/tmp/h7-composer-wrapper-20261114
tmp=/data/local/tmp/h7-param-full-test
helper=/data/local/tmp/h7-private-mount-exec
endpoint=/dev/binderfs/h7-lab-token-20261121-2
phase=${1:-trace}
if [ "$phase" = trace ]; then
    render_source=/data/local/tmp/h7-samgr-trace-render-service.so
elif [ "$phase" = screen ]; then
    render_source=/data/local/tmp/h7-screen-callback-render-service.so
elif [ "$phase" = process ]; then
    render_source=/data/local/tmp/h7-process-screen-render-service.so
elif [ "$phase" = process-step ]; then
    render_source=/data/local/tmp/h7-process-screen-render-service.so
elif [ "$phase" = disconnect-step ]; then
    render_source=/data/local/tmp/h7-disconnect-screen-render-service.so
elif [ "$phase" = default-step ]; then
    render_source=/data/local/tmp/h7-default-screen-render-service.so
elif [ "$phase" = agent-step ]; then
    render_source=/data/local/tmp/h7-agent-default-screen-render-service.so
elif [ "$phase" = hwcdead ]; then
    render_source=/data/local/tmp/h7-hwc-dead-render-service.so
elif [ "$phase" = getconnect ]; then
    render_source=/data/local/tmp/h7-getconnect-field-render-service.so
elif [ "$phase" = token-trace ]; then
    render_source=/data/local/tmp/h7-samgr-trace-render-service.so
else
    render_source=/data/local/tmp/h7-local-render-service.so
fi
if [ "$phase" = animation ] || [ "$phase" = animation-token ] || [ "$phase" = connect ] || [ "$phase" = getconnect ] || [ "$phase" = process-step ] || [ "$phase" = disconnect-step ] || [ "$phase" = default-step ] || [ "$phase" = agent-step ] || [ "$phase" = client-step ] || [ "$phase" = client-connect-step ] || [ "$phase" = client-samgr-step ] || [ "$phase" = client-vtarget-step ] || [ "$phase" = client-proxy-ondemand ] || [ "$phase" = client-proxy-cache ] || [ "$phase" = client-proxy-remote ] || [ "$phase" = samgr-query-step ] || [ "$phase" = samgr-get-step ] || [ "$phase" = samgr-entry-step ] || [ "$phase" = samgr-getentry-step ] || [ "$phase" = samgr-loadremote-step ] || [ "$phase" = samgr-tokenaccept-step ] || [ "$phase" = samgr-handlerhit-step ] || [ "$phase" = samgr-said-step ] || [ "$phase" = samgr-permissionbranch-step ] || [ "$phase" = samgr-permission-nop-connect ] || [ "$phase" = samgr-token ] || [ "$phase" = samgr-token-patched ]; then
    composer_source=/data/local/tmp/h7-window-service-audit-20261122/composer-layer-abi.so
else
    composer_source=/data/local/tmp/h7-dby-composer-vdi.so
fi
if [ "$phase" = token ]; then
    samgr_source=/data/local/tmp/h7-original-samgr
    render_command=/h7_render_token_launcher
elif [ "$phase" = token-patched ]; then
    samgr_source=/data/local/tmp/h7-permission-samgr
    render_command=/h7_render_token_launcher
elif [ "$phase" = token-trace ]; then
    samgr_source=/data/local/tmp/h7-permission-samgr
    render_command=/h7_render_token_launcher
elif [ "$phase" = samgr-token ]; then
    samgr_source=/data/local/tmp/h7-original-samgr
    render_command=/h7_render_samgr_token_launcher
elif [ "$phase" = samgr-token-patched ]; then
    samgr_source=/data/local/tmp/h7-permission-samgr
    render_command=/h7_render_samgr_token_launcher
elif [ "$phase" = animation-token ]; then
    samgr_source=/data/local/tmp/h7-permission-samgr
    render_command=/h7_render_samgr_token_launcher
else
    samgr_source=/data/local/tmp/h7-permission-samgr
    render_command=/system/bin/render_service
fi
if [ "$phase" = samgr-query-step ]; then
    samgr_source=/data/local/tmp/h7-samgr-query-probe
fi
if [ "$phase" = samgr-get-step ]; then
    samgr_source=/data/local/tmp/h7-samgr-get-sa-probe
fi
if [ "$phase" = samgr-entry-step ]; then
    samgr_source=/data/local/tmp/h7-samgr-remote-entry-probe
fi
if [ "$phase" = samgr-getentry-step ]; then
    samgr_source=/data/local/tmp/h7-samgr-get-entry-probe
fi
if [ "$phase" = samgr-loadremote-step ]; then
    samgr_source=/data/local/tmp/h7-samgr-loadremote-entry-probe
fi
if [ "$phase" = samgr-tokenaccept-step ]; then
    samgr_source=/data/local/tmp/h7-samgr-tokenaccept-entry-probe
fi
if [ "$phase" = samgr-handlerhit-step ]; then
    samgr_source=/data/local/tmp/h7-samgr-handlerhit-entry-probe
fi
if [ "$phase" = samgr-said-step ]; then
    samgr_source=/data/local/tmp/h7-samgr-said-entry-probe
fi
if [ "$phase" = samgr-permissionbranch-step ]; then
    samgr_source=/data/local/tmp/h7-samgr-permissionbranch-entry-probe
fi
if [ "$phase" = samgr-permission-nop-connect ]; then
    samgr_source=/data/local/tmp/h7-samgr-permission-nop
fi
if [ "$phase" = animation-token ]; then
    animation_program=/h7_bootanimation_token_launcher
    animation_argument=/animation-probe/bootanimation-skip-rs-wait
else
    animation_program=/animation-probe/bootanimation-skip-rs-wait
    animation_argument=
fi

client_probe_library=/data/local/tmp/h7-client-proxy-probe-base.so
client_connect_probe_library=/data/local/tmp/h7-client-connect-probe-base.so
client_samgr_probe_library=/data/local/tmp/h7-client-samgr-probe-base.so
client_vtarget_probe_library=/data/local/tmp/h7-client-vtarget-probe-base.so
samgr_proxy_ondemand_probe=/data/local/tmp/h7-samgr-proxy-ondemand-probe.so
samgr_proxy_cache_probe=/data/local/tmp/h7-samgr-proxy-cache-probe.so
samgr_proxy_remote_probe=/data/local/tmp/h7-samgr-proxy-remote-probe.so
samgr_proxy_generic_probe=/data/local/tmp/h7-samgr-proxy-generic-probe.so

param_pid=
samgr_pid=
samgr_trace_pid=
render_pid=
paramwatcher_pid=
window_pid=
access_pid=

cleanup() {
    for pid in "$access_pid" "$render_pid" "$window_pid" "$paramwatcher_pid" "$samgr_trace_pid" "$samgr_pid" "$param_pid"; do
        [ -n "$pid" ] || continue
        kill -KILL "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
    done
    chown 0:0 "$endpoint" 2>/dev/null || true
    chmod 0600 "$endpoint" 2>/dev/null || true
}
trap cleanup EXIT

[ -c "$endpoint" ]
[ "$(stat -c '%t:%T' "$endpoint")" = "1e4:6" ]
[ "$(stat -c '%t:%T' "$endpoint")" != "$(stat -c '%t:%T' /dev/binder)" ]

mkdir -p "$root/dev/dri" "$root/dev/unix/socket" "$root/proc" \
    "$root/etc/param" "$root/system/etc/param" "$root/vendor/log"
: > "$root/vendor/log/dby-composer-trace.log"
chmod 0666 "$root/vendor/log/dby-composer-trace.log"

# Each isolation run needs a fresh parameter workspace.
if [ -d "$root/dev/__parameters__" ]; then
    backup=$(mktemp -d "$root/param-workspace.XXXXXX")
    mv "$root/dev/__parameters__" "$backup/"
fi
if [ -S "$root/dev/unix/socket/paramservice" ]; then
    rm "$root/dev/unix/socket/paramservice"
fi

: > /data/local/tmp/h7-samgr-diagnostic-kmsg
chmod 0666 /data/local/tmp/h7-samgr-diagnostic-kmsg

for spec in \
    "$tmp/params:$root/etc/param" \
    "$tmp/params:$root/system/etc/param" \
    "$tmp/param-only-init-full-fixed:$root/param-only-init" \
    "/data/local/tmp/h7-param:$root/system/bin/param" \
    "$samgr_source:$root/system/bin/samgr" \
    "/data/local/tmp/h7-local-composer-hdi.so:$root/lib64/libdisplay_composer_hdi_impl_1.5.z.so" \
    "$render_source:$root/lib64/librender_service.z.so" \
    "$composer_source:$root/vendor/lib64/libdisplay_composer_vdi_impl.z.so" \
    "/data/local/tmp/h7-buffer-chain-20261122/vendor-import/lib64/libdisplay_buffer_vdi_impl.z.so:$root/vendor/lib64/libdisplay_buffer_vdi_impl.z.so" \
    "/data/local/tmp/h7-bootanimation-skip-rs-wait:$root/animation-probe/bootanimation-skip-rs-wait" \
    "/data/local/tmp/h7-rs-connect-probe:$root/rs_connect_to_render_probe" \
    "/data/local/tmp/h7-buffer-chain-20261122/rs_nativewindow_probe:$root/rs_connect_to_render_linked_probe" \
    "/data/local/tmp/h7-render-token-launcher:$root/h7_render_token_launcher" \
    "/data/local/tmp/h7-render-samgr-token-launcher:$root/h7_render_samgr_token_launcher" \
    "/data/local/tmp/h7-bootanimation-token-launcher:$root/h7_bootanimation_token_launcher" \
    "/data/local/tmp/h7-composer-syscalls-new:$root/composer_syscalls" \
    "/data/local/tmp/h7-process-screen-render-service.so:$root/lib64/process-screen-render-service.so" \
    "/data/local/tmp/h7-disconnect-screen-render-service.so:$root/lib64/disconnect-screen-render-service.so" \
    "/data/local/tmp/h7-default-screen-render-service.so:$root/lib64/default-screen-render-service.so" \
    "/data/local/tmp/h7-agent-default-screen-render-service.so:$root/lib64/agent-default-screen-render-service.so" \
    "$client_probe_library:$root/lib64/client-proxy-probe-base.so" \
    "$client_connect_probe_library:$root/lib64/client-connect-probe-base.so" \
    "$client_samgr_probe_library:$root/lib64/client-samgr-probe-base.so" \
    "$client_vtarget_probe_library:$root/lib64/client-vtarget-probe-base.so" \
    "$samgr_proxy_ondemand_probe:$root/lib64/samgr-proxy-ondemand-probe.so" \
    "$samgr_proxy_cache_probe:$root/lib64/samgr-proxy-cache-probe.so" \
    "$samgr_proxy_remote_probe:$root/lib64/samgr-proxy-remote-probe.so" \
    "$samgr_proxy_generic_probe:$root/lib64/samgr-proxy-generic-probe.so" \
    "/data/local/tmp/h7-hwc-dead-render-service.so:$root/lib64/hwc-dead-render-service.so" \
    "/data/local/tmp/h7-getconnect-field-render-service.so:$root/lib64/getconnect-field-render-service.so" \
    "/dev/access_token_id:$root/dev/access_token_id" \
    "/dev/ashmem:$root/dev/ashmem" \
    "/dev/null:$root/dev/null" \
    "/dev/urandom:$root/dev/urandom" \
    "/dev/random:$root/dev/random" \
    "/dev/zero:$root/dev/zero" \
    "/dev/dri/card0:$root/dev/dri/card0" \
    "/data/local/tmp/h7-samgr-diagnostic-kmsg:$root/dev/kmsg" \
    "$endpoint:$root/dev/binder"
do
    target=${spec#*:}
    [ -e "$target" ] || touch "$target"
    "$helper" -b "${spec%%:*}" "$target"
done

# adb push does not preserve the executable bit on some staging paths; bind
# mounts inherit the source inode mode, so enforce it before any chroot exec.
chmod 0755 "$root/system/bin/samgr" "$root/h7_samgr_identity" \
    "$root/composer_syscalls" 2>/dev/null || true

mkdir -p "$root/vendor/lib64/passthrough"
"$helper" -b /data/local/tmp/h7-buffer-chain-20261122/vendor-built/lib64/passthrough "$root/vendor/lib64/passthrough"
# The public probe links the same pre-existing diagnostic-only frame stub.
"$helper" -b /data/local/tmp/h7-buffer-chain-20261122/libframe_stub.so "$root/animation-probe/libframe_stub.so"
touch "$root/buffer_chain_launcher" "$root/lib64/libh7_buffer_local_policy.so"
"$helper" -b /data/local/tmp/h7-rs-event-audit-20261122/event_dispatch_launcher "$root/buffer_chain_launcher"
"$helper" -b /data/local/tmp/h7-rs-event-audit-20261122/libh7_buffer_wait_policy.so "$root/lib64/libh7_buffer_local_policy.so"
# Reuse the exact Mesa/KGSL runtime used by the verified offscreen probe.
mkdir -p "$root/vendor/lib64/chipsetsdk"
"$helper" -b /data/local/tmp/h7-buffer-chain-20261122/mesa-complete "$root/vendor/lib64/chipsetsdk"
for gpu_node in kgsl-3d0 ion; do
    [ -c "/dev/$gpu_node" ]
    [ -e "$root/dev/$gpu_node" ] || touch "$root/dev/$gpu_node"
    "$helper" -b "/dev/$gpu_node" "$root/dev/$gpu_node"
done
touch "$root/lib64/libh7_egl_forward_trace.so"
"$helper" -b /data/local/tmp/h7-buffer-chain-20261122/libh7_egl_forward_trace.so "$root/lib64/libh7_egl_forward_trace.so"
mkdir -p "$root/mesa-deps"
"$helper" -b /data/local/tmp/h7-loader-test-20261107/lib64 "$root/mesa-deps"
touch "$root/lib64/libh7_exit_request_trace.so"
"$helper" -b /data/local/tmp/h7-buffer-chain-20261122/libh7_exit_request_trace.so "$root/lib64/libh7_exit_request_trace.so"
touch "$root/rs_thread_snapshot"
"$helper" -b /data/local/tmp/h7-buffer-chain-20261122/rs_thread_snapshot "$root/rs_thread_snapshot"
mkdir -p "$root/event-audit"
"$helper" -b /data/local/tmp/h7-rs-event-audit-20261122 "$root/event-audit"
touch "$root/lib64/libh7_event_dispatch_trace.so"
"$helper" -b /data/local/tmp/h7-rs-event-audit-20261122/libh7_event_dispatch_trace.so "$root/lib64/libh7_event_dispatch_trace.so"
mkdir -p "$root/system/profile"
touch "$root/lib64/libparam_watcher.z.so" "$root/system/profile/param_watcher.json"
"$helper" -b /data/local/tmp/h7-rs-event-audit-20261122/param-service/system/lib64/libparam_watcher.z.so "$root/lib64/libparam_watcher.z.so"
"$helper" -b /data/local/tmp/h7-rs-event-audit-20261122/param-service/system/profile/param_watcher.json "$root/system/profile/param_watcher.json"
touch "$root/param_service_launcher" "$root/lib64/libh7_param_identity_trace.so"
"$helper" -b /data/local/tmp/h7-rs-event-audit-20261122/param_service_launcher "$root/param_service_launcher"
"$helper" -b /data/local/tmp/h7-rs-event-audit-20261122/libh7_param_identity_trace.so "$root/lib64/libh7_param_identity_trace.so"
mkdir -p "$root/system/etc/multimediaplugin/image" "$root/system/lib64"
"$helper" -b /data/local/tmp/h7-rs-event-audit-20261122/image-runtime/selected-meta "$root/system/etc/multimediaplugin/image"
for source in /data/local/tmp/h7-rs-event-audit-20261122/image-runtime/lib64/*.so; do
    name=${source##*/}
    for dir in "$root/lib64" "$root/system/lib64"; do
        [ -e "$dir/$name" ] || touch "$dir/$name"
        "$helper" -b "$source" "$dir/$name"
    done
done
mkdir -p "$root/window-lab"
"$helper" -b /data/local/tmp/h7-window-service-audit-20261122 "$root/window-lab"
touch "$root/system/profile/w.json"
"$helper" -b /data/local/tmp/h7-window-service-audit-20261122/w.json "$root/system/profile/w.json"
# All writes stay under the pre-existing private experimental root.
[ "$(readlink -f "$root/data")" = "$root/data" ]
[ ! -L "$root/data" ]
mkdir -p "$root/ability-lab" "$root/system/etc/access_token" \
 "$root/data/service/el0/access_token" "$root/data/service/el1/public/access_token"
"$helper" -b /data/local/tmp/h7-ability-service-audit-20261122 "$root/ability-lab"
for spec in \
 "/ability-lab/system/profile/accesstoken_service.json:/system/profile/accesstoken_service.json" \
 "/ability-lab/system/variant/tablet/base/etc/access_token/accesstoken_config.json:/system/etc/access_token/accesstoken_config.json" \
 "/ability-lab/system/variant/tablet/china/etc/access_token/accesstoken_permission_features.json:/system/etc/access_token/accesstoken_permission_features.json" \
 "/ability-lab/system/etc/access_token/permission_definitions.json:/system/etc/access_token/permission_definitions.json"
do
 src="$root${spec%%:*}";dst="$root${spec#*:}"
 [ -e "$dst" ] || touch "$dst"
 "$helper" -b "$src" "$dst"
done
if [ -e "$root/data/service/el0/access_token/nativetoken.json" ]; then
 backup=$(mktemp -d "$root/native-token-before.XXXXXX")
 cp -p "$root/data/service/el0/access_token/nativetoken.json" "$backup/"
 echo "NATIVE_DB_BACKUP=$backup"
fi
mkdir -p "$root/system/etc/selinux/targeted/contexts" "$root/vendor/etc/selinux/targeted/contexts"
for spec in \
 "/ability-lab/security-config/system/system/etc/selinux/targeted/contexts/file_contexts:/system/etc/selinux/targeted/contexts/file_contexts" \
 "/ability-lab/security-config/vendor/etc/selinux/targeted/contexts/file_contexts:/vendor/etc/selinux/targeted/contexts/file_contexts"
do
 src="$root${spec%%:*}";dst="$root${spec#*:}"
 [ -e "$dst" ] || touch "$dst"
 "$helper" -b "$src" "$dst"
done
touch "$root/system/profile/f.json"
"$helper" -b "$root/ability-lab/f.json" "$root/system/profile/f.json"
mount -t proc -o ro,nosuid,nodev,noexec proc "$root/proc"

chmod 0755 "$root/lib64/librender_service.z.so"
chown 0:5555 "$endpoint"
chmod 0660 "$endpoint"
if [ "$phase" = samgr-query-step ] || [ "$phase" = samgr-get-step ] || [ "$phase" = samgr-entry-step ] || [ "$phase" = samgr-getentry-step ] || [ "$phase" = samgr-loadremote-step ] || [ "$phase" = samgr-tokenaccept-step ] || [ "$phase" = samgr-handlerhit-step ] || [ "$phase" = samgr-said-step ] || [ "$phase" = samgr-permissionbranch-step ] || [ "$phase" = samgr-permission-nop-connect ]; then
    sha256sum "$root/system/bin/samgr"
fi

chroot "$root" /param-only-init > "$root/param-permission.log" 2>&1 &
param_pid=$!
for attempt in 1 2 3 4 5 6; do
    [ -S "$root/dev/unix/socket/paramservice" ] && break
    kill -0 "$param_pid"
    sleep 1
done
[ -S "$root/dev/unix/socket/paramservice" ]
echo PARAM_SERVER_SOCKET_READY

# Entry probes place brk at a hot stub entry. The tracer must own SAMgr from
# exec, because the breakpoint can fire during SAMgr startup before any
# post-start attach could happen.
if [ "$phase" = samgr-entry-step ] || [ "$phase" = samgr-getentry-step ] || [ "$phase" = samgr-loadremote-step ] || [ "$phase" = samgr-tokenaccept-step ] || [ "$phase" = samgr-handlerhit-step ] || [ "$phase" = samgr-said-step ] || [ "$phase" = samgr-permissionbranch-step ]; then
    if [ "$phase" = samgr-entry-step ]; then
        early_samgr_probe_log="$root/samgr-entry-probe.log"
        early_bp_original=d10203ff
    elif [ "$phase" = samgr-getentry-step ]; then
        early_samgr_probe_log="$root/samgr-getentry-probe.log"
        early_bp_original=d101c3ff
    elif [ "$phase" = samgr-loadremote-step ]; then
        early_samgr_probe_log="$root/samgr-loadremote-probe.log"
        early_bp_original=d10543ff
    elif [ "$phase" = samgr-tokenaccept-step ]; then
        early_samgr_probe_log="$root/samgr-tokenaccept-probe.log"
        early_bp_original=aa1603e0
    elif [ "$phase" = samgr-handlerhit-step ]; then
        early_samgr_probe_log="$root/samgr-handlerhit-probe.log"
        early_bp_original=f9401535
    elif [ "$phase" = samgr-said-step ]; then
        early_samgr_probe_log="$root/samgr-said-probe.log"
        early_bp_original=53187c08
    else
        early_samgr_probe_log="$root/samgr-permissionbranch-probe.log"
        early_bp_original=36000880
    fi
    : > "$early_samgr_probe_log"
    : > "$root/samgr-permission.log"
    H7_MULTITHREAD=1 H7_BP_ORIGINAL="$early_bp_original" \
        timeout -k 2 120 chroot "$root" \
        /h7_samgr_identity \
        > "$early_samgr_probe_log" 2>&1 &
    samgr_trace_pid=$!
    samgr_pid=
    samgr_host_pid=
    for attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
        samgr_host_pid=$(ps -A -o PID,NAME | awk '$2=="samgr" && $1!=942 {print $1; exit}')
        [ -n "$samgr_host_pid" ] && break
        kill -0 "$samgr_trace_pid" 2>/dev/null || break
        sleep 0.5
    done
    [ -n "$samgr_host_pid" ]
    echo "SAMGR_HOST_PID=$samgr_host_pid"
    echo "EARLY_SAMGR_TRACE_PID=$samgr_trace_pid"
    samgr_ready=0
    for attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25; do
        if grep -aq 'SAMGR: set samgr ready' /data/local/tmp/h7-samgr-diagnostic-kmsg; then
            samgr_ready=1
            break
        fi
        [ -d "/proc/$samgr_host_pid" ] || break
        kill -0 "$samgr_trace_pid" 2>/dev/null || break
        sleep 1
    done
    echo "SAMGR_READY=$samgr_ready"
    [ -d "/proc/$samgr_host_pid" ]
    kill -0 "$samgr_trace_pid"
else
    chroot "$root" /h7_samgr_identity > "$root/samgr-permission.log" 2>&1 &
    samgr_pid=$!
    sleep 3
    kill -0 "$samgr_pid"
    echo "SAMGR_PID=$samgr_pid"
fi


export LD_LIBRARY_PATH=/ability-lab/lib64:/window-lab/lib64:/animation-probe:/lib64:/vendor/lib64:/mesa-deps
# Init normally generates all native IDs before starting the token manager.
timeout -k 1 15 chroot "$root" /ability-lab/native_service_launcher --seed-only > "$root/native-token-seed.log" 2>&1 && seed_rc=0 || seed_rc=$?
echo "NATIVE_SEED_EXIT=$seed_rc"
cat "$root/native-token-seed.log"
[ "$seed_rc" = 0 ] || exit 51
ls -l "$root/data/service/el0/access_token/nativetoken.json"
H7_IDENTITY_PRELOAD=/lib64/libh7_param_identity_trace.so chroot "$root" /ability-lab/native_service_launcher accesstoken_service /system/bin/sa_main /system/profile/accesstoken_service.json > "$root/access-token.log" 2>&1 &
access_pid=$!
ready=0
: > "$root/access-token-ready.log"
for attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
 echo "ACCESS_QUERY_ATTEMPT=$attempt TIME=$(date +%s)" >> "$root/access-token-ready.log"
 if timeout -k 1 2 chroot "$root" /event-audit/sa_query_probe 3503 >> "$root/access-token-ready.log" 2>&1; then ready=1;break;fi
 kill -0 "$access_pid" 2>/dev/null || break
 sleep 1
done
echo "ACCESS_TOKEN_PID=$access_pid READY=$ready"
cat "$root/access-token.log" "$root/access-token-ready.log"
if timeout -k 1 2 chroot "$root" /event-audit/sa_query_probe 999999; then echo INVALID_SA_FALSE_POSITIVE;exit 52;fi
[ "$ready" = 1 ] || exit 53
H7_IDENTITY_PRELOAD=/lib64/libh7_param_identity_trace.so timeout -k 1 20 chroot "$root" /ability-lab/native_service_launcher foundation /ability-lab/native_token_query_ipc > "$root/native-token-query.log" 2>&1 && query_rc=0 || query_rc=$?
echo "NATIVE_TOKEN_QUERY_EXIT=$query_rc"
cat "$root/native-token-query.log"
[ "$query_rc" = 0 ] || exit 54
H7_IDENTITY_PRELOAD=/lib64/libh7_param_identity_trace.so chroot "$root" /ability-lab/native_service_launcher foundation /ability-lab/foundation_core_bootstrap > "$root/foundation-core.log" 2>&1 &
window_pid=$!
echo "FOUNDATION_PID=$window_pid TIME=$(date +%s)"
: > "$root/foundation-ready.log"
for attempt in 1 2 3 4 5 6 7 8 9 10; do
 echo "FOUNDATION_QUERY_ATTEMPT=$attempt TIME=$(date +%s)" >> "$root/foundation-ready.log"
 for said in 401 180 501 182 3299 4606 4607; do
  timeout -k 1 2 chroot "$root" /event-audit/sa_query_probe "$said" >> "$root/foundation-ready.log" 2>&1 || true
 done
 kill -0 "$window_pid" 2>/dev/null || break
 sleep 1
done
cat "$root/foundation-core.log" "$root/foundation-ready.log"
kill -0 "$access_pid"
echo ACCESS_TOKEN_LIVE_AFTER_OBSERVATION=1
