#!/system/bin/sh
i=0
while [ $i -lt 6 ]; do
    i=$((i+1))
    unshare -m -n -p -f /system/bin/true
    echo "attempt=$i rc=$?"
    sleep 3
done