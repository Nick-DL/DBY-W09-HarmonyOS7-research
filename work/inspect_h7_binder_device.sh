#!/system/bin/sh
P=${1:?pid}
echo "==STATUS=="
grep -E '^(Name|Pid|PPid|Uid|Gid|NSpid|Seccomp):' /proc/$P/status
echo "==FD=="
ls -l /proc/$P/fd
echo "==NODES=="
for n in /dev/binder /dev/binderfs/h7-lab-uid5555 /dev/binderfs/h7-lab-token-20261121-1 /dev/binderfs/h7-lab-token-20261121-2; do
  if [ -e "$n" ]; then
    stat -Lc "$n %t:%T ino=%i" "$n"
  fi
done
echo "==FDINFO=="
for f in /proc/$P/fd/*; do
  t=$(readlink "$f")
  case "$t" in
    *binder*)
      echo "$f -> $t"
      stat -Lc 'dev=%t:%T ino=%i' "$f"
      di=${f##*/}
      cat /proc/$P/fdinfo/$di
      ;;
  esac
done
echo "==DEBUGFS-STATE=="
if [ -r /sys/kernel/debug/binder/state ]; then
  grep -A40 "^proc $P\$" /sys/kernel/debug/binder/state
fi
echo "==END=="
