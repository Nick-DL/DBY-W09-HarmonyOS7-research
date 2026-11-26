#!/bin/bash
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
R=$P/work/iteration-research
S=/var/tmp/w10sys
echo "=== [1] kernel config: USB gadget/network/adb/net ==="
zcat "$R/config.gz" 2>/dev/null | grep -E '^CONFIG_(USB_CONFIGFS|USB_F_|USB_GADGET|USB_ETH|USB_ACM|USB_MASS_STORAGE|USB_ANDROID|CONFIGFS_FS|USB_DWC3|TYPEC|USB_G|USBIP|NET|TUN|OVERLAY_FS|FUSE_FS)' | head -60
echo
echo "=== [2] donor adbd/hdcd/hdc ==="
find "$S" -maxdepth 4 \( -name 'adbd' -o -name 'hdcd' -o -name 'hdc*' \) 2>/dev/null | head -20
echo "-- system/bin hdc/adb/usb matches:"
ls "$S/system/bin" 2>/dev/null | grep -i -E 'hdc|adbd|usb|debug' | head -20
echo "-- vendor/bin:"
ls "$S/vendor/bin" 2>/dev/null | grep -i -E 'hdc|adbd|usb|debug' | head -20
echo
echo "=== [3] baseline images ==="
ls -l "$P/outputs/baseline-20261107" 2>/dev/null | head -20
echo
echo "=== [4] preinit: data mount + exec-from-data ==="
grep -n 'sda40\|/mnt/data\|mount data' "$P/work/boot-image/h7/h7_preinit_v116.c" | head -10
echo "-- exec of binaries from paths:"
grep -n 'SYS_execve' "$P/work/boot-image/h7/h7_preinit_v116.c" | head -10
echo
echo "=== [5] harness build script: what gets packed ==="
sed -n '1,60p' "$P/work/harness-v2/tools/build_probe_image.sh" 2>/dev/null | head -60
