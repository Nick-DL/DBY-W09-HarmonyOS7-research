#!/system/bin/sh
for p in /proc/[0-9]*; do
    pid=${p#/proc/}
    cmd=$(tr '\0' ' ' < "$p/cmdline" 2>/dev/null)
    case "$cmd" in
        *h7*|*samgr*|*render_service*|*hilog_sink*|*composer_syscalls*|*rs_connect*)
            echo "PID $pid : $cmd"
            ;;
    esac
    if grep -qa h7-composer "$p/mountinfo" 2>/dev/null; then
        echo "MOUNT-LEFTOVER PID $pid : $cmd"
    fi
done