#!/bin/bash
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
R=$P/work/iteration-research
echo "=== USB gadget configs (targeted) ==="
zcat "$R/config.gz" 2>/dev/null | grep -E '^CONFIG_(USB_CONFIGFS|USB_F_|USB_GADGET|USB_LIBCOMPOSITE|USB_DWC3|USB_ETH|USB_ACM|USB_MASS|CONFIGFS_FS|TYPEC|USB_ROLE|USB_G_|USB_XHCI|USB_HOST)' | sort | head -80
echo
echo "=== donor hdc config + sh ==="
echo "--- hdcd.cfg:"
sed -n '1,60p' /var/tmp/w10sys/system/etc/init/hdcd.cfg 2>/dev/null
echo "--- hdc.para:"
cat /var/tmp/w10sys/system/etc/param/hdc.para 2>/dev/null | head -20
echo "--- donor sh:"
ls -l /var/tmp/w10sys/system/bin/sh /var/tmp/w10sys/bin/sh 2>/dev/null
echo "--- donor busybox/toybox:"
ls /var/tmp/w10sys/system/bin | grep -i -E '^busybox$|^toybox$' | head
echo
echo "=== hdcd binary info ==="
ls -l /var/tmp/w10sys/system/bin/hdcd
strings -a /var/tmp/w10sys/system/bin/hdcd 2>/dev/null | grep -a -E 'usb|USB|hdc|HDC|configfs|functionfs|/dev/' | head -25
echo
echo "=== stock recovery ramdisk unpack attempt ==="
ls -l /mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/recovery_ramdisk.img 2>/dev/null
file /mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/recovery_ramdisk.img 2>/dev/null
