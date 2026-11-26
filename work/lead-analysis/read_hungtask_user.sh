#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
git -C "$K" show HEAD:drivers/hungtask/hungtask_user.c > /tmp/htuser.c
echo "lines: $(wc -l < /tmp/htuser.c)"
sed -n '1,260p' /tmp/htuser.c
echo "==== base.c userlist attr region ===="
sed -n '1100,1200p' /tmp/htuser.c 2>/dev/null || true
git -C "$K" show HEAD:drivers/hungtask/hungtask_base.c > /tmp/htbase.c
sed -n '860,960p' /tmp/htbase.c
echo "==== base.c userlist store ===="
grep -n 'userlist_attr\|htuser' /tmp/htbase.c | head -20
