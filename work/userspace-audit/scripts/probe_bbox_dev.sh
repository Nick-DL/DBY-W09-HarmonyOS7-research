#!/bin/bash
set -u
K=/var/tmp/matepad11-kernel4-reference
echo "=== bbox device node names ==="
grep -rn 'bboxdevice\|bbox_dev\|"bbox"\|virtual/bbox\|bbox_class\|bbox_class' "$K/drivers" "$K/fs" --include='*.c' --include='*.h' 2>/dev/null | head -30
echo
echo "=== any char device registration under blackbox/himntn ==="
grep -rn 'misc_register\|cdev_add\|register_chrdev\|alloc_chrdev\|device_create' "$K/drivers/blackbox" "$K/drivers/himntn"* "$K/drivers/hw"* 2>/dev/null | head -20
echo
echo "=== find himntn/bbox dirs ==="
find "$K/drivers" -maxdepth 2 -iname '*himntn*' -o -maxdepth 2 -iname '*bbox*' -o -maxdepth 2 -iname '*blackbox*' 2>/dev/null
echo
echo "=== grep bbox in drivers/Makefile, Kconfig ==="
grep -rn 'bbox\|blackbox' "$K/drivers/Makefile" "$K/drivers/Kconfig" 2>/dev/null
echo
echo "=== grep 'dev' sysfs attr near bbox in blackbox_core ==="
grep -n 'dev\|attr\|show\|store' "$K/drivers/blackbox/blackbox_core.c" | head -40
