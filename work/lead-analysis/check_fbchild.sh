#!/bin/bash
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
echo "=== setuid/chroot in fb_screen.h ==="
grep -n 'setuid\|setgid\|chroot\|setgroups\|capset' "$H/fb_screen.h" | head -20
echo "=== fb_screen_child start ==="
grep -n 'static void fb_screen_child' "$H/fb_screen.h"
sed -n "$(grep -n 'static void fb_screen_child' "$H/fb_screen.h" | head -1 | cut -d: -f1),+40p" "$H/fb_screen.h"
