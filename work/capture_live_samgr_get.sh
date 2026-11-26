#!/system/bin/sh
# Run one lab phase inside a private mount/network/PID namespace, with the
# lab hilog sink attached so H7 component logs are captured into run.out.
OUT=/data/local/tmp/h7cap
PHASE=${1:-samgr-get-step}
ROOT=/data/local/tmp/h7-composer-wrapper-20261114
mkdir -p "$OUT" 2>/dev/null || true
rm -f "$OUT"/* 2>/dev/null || true
cp -f /data/local/tmp/h7-hilog-sink "$ROOT/hilog_sink" 2>/dev/null || true
# unshare(2) sometimes returns EPERM for minutes after a previous run tears down
# its PID namespace. Try the full isolation first, then fall back to a mount-only
# namespace (the lab binder node is already private to the lab root, so binder
# isolation does not depend on the network namespace).
attempt=1
while [ $attempt -le 8 ]; do
    launched=0
    for flags in "-m" "-m -n -p"; do
        # shellcheck disable=SC2086
        unshare $flags -f /data/local/tmp/h7-private-mount-exec /system/bin/sh -c \
            "chroot $ROOT /hilog_sink /dev/unix/socket 200 & sink=\$!; /system/bin/sh /data/local/tmp/run_samgr_permission_device.sh $PHASE; kill \$sink 2>/dev/null" \
            > "$OUT/run.out" 2>&1 &
        run_pid=$!
        sleep 2
        if grep -q 'unshare: Operation not permitted' "$OUT/run.out" 2>/dev/null; then
            echo "UNSHARE_EPERM attempt=$attempt flags=$flags" >> "$OUT/poll.log"
            wait "$run_pid" 2>/dev/null || true
            continue
        fi
        echo "UNSHARE_OK attempt=$attempt flags=$flags" >> "$OUT/poll.log"
        launched=1
        break
    done
    [ "$launched" = 1 ] && break
    attempt=$((attempt+1))
    sleep 20
done
i=0
while [ $i -lt 40 ]; do
    sleep 2
    i=$((i+1))
    SAM=$(ps -A -o PID,NAME | awk '$2=="samgr" && $1!=942 {print $1}' | head -1)
    CLI=$(ps -A -o NAME | grep -E 'rs_connect|bootanimation' | head -1)
    echo "t=$((i*2)) sam=$SAM cli=$CLI" >> "$OUT/poll.log"
    if [ -n "$SAM" ] && [ -n "$CLI" ]; then
        CLI=$(ps -A -o PID,NAME | grep -E 'rs_connect|bootanimation' | awk '{print $1}' | head -1)
        echo "CAPTURE sam=$SAM cli=$CLI" >> "$OUT/poll.log"
        echo "$SAM" > "$OUT/sam.pid"
        echo "$CLI" > "$OUT/cli.pid"
        ps -A -o PID,PPID,USER,NAME > "$OUT/ps.txt" 2>&1
        cat /proc/$SAM/status > "$OUT/sam.status" 2>&1
        cat /proc/$CLI/status > "$OUT/cli.status" 2>&1
        tr '\0' ' ' < /proc/$SAM/cmdline > "$OUT/sam.cmdline" 2>&1
        tr '\0' ' ' < /proc/$CLI/cmdline > "$OUT/cli.cmdline" 2>&1
        ls -l /proc/$SAM/fd > "$OUT/sam.fd" 2>&1
        ls -l /proc/$CLI/fd > "$OUT/cli.fd" 2>&1
        for f in /proc/$SAM/fd/* /proc/$CLI/fd/*; do
            t=$(readlink "$f" 2>/dev/null)
            case "$t" in
                *binder*) echo "$f -> $t" >> "$OUT/binder.fd"; stat -Lc 'dev=%t:%T ino=%i mode=%F' "$f" >> "$OUT/binder.fd" 2>&1 ;;
            esac
        done
        cat /sys/kernel/debug/binder/state > "$OUT/state.txt" 2>&1
        cat /sys/kernel/debug/binder/stats > "$OUT/stats.txt" 2>&1
        cat /sys/kernel/debug/binder/transaction_log > "$OUT/transaction_log.txt" 2>&1
        cat /sys/kernel/debug/binder/failed_transaction_log > "$OUT/failed_transaction_log.txt" 2>&1
        grep -A60 "^proc $SAM$" "$OUT/state.txt" > "$OUT/sam.state" 2>&1
        grep -A60 "^proc $CLI$" "$OUT/state.txt" > "$OUT/cli.state" 2>&1
        grep -n "h7-lab" "$OUT/state.txt" | head -40 > "$OUT/contexts.txt" 2>&1
        break
    fi
done
wait
echo DONE >> "$OUT/poll.log"