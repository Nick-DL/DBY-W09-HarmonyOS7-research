#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== files with hungtask/userlist ==="
git -C "$K" grep -l 'userlist' HEAD -- 2>/dev/null | head -20
echo
echo "=== grep hungtask_userlist ==="
git -C "$K" grep -n 'hungtask_userlist\|hung_task_user\|userlist' HEAD -- 2>/dev/null | head -30
