#!/bin/bash
set -u
K=/var/tmp/matepad11-kernel4-reference
echo "=== kernel source: hdf_io / 0x6201 / HDF_IO_SERVICE ==="
grep -rn 'hdf_io\|HDF_IO\|0x6201\|hdf_kevent\|hdf_devhost' "$K" --include='*.c' --include='*.h' --include='Kconfig*' --include='Makefile' 2>/dev/null | head -20
echo "=== kernel source: CONFIG_KEYS ==="
grep -n 'CONFIG_KEYS' /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config | head
echo "=== kernel source: keyctl add_key in source (sanity) ==="
ls "$K/security/keys" | head
echo "=== kernel source: ioctl 'B' type (0x42) definitions ==="
grep -rnE "_IO(W|R|WR)?\('B'|_IO(W|R|WR)?\(\"B\"|_IOW\('E'" "$K/include" "$K/fs" "$K/drivers" 2>/dev/null | head -30
echo "=== kernel source: access_tokenid.h full ==="
cat "$K/include/linux/access_tokenid.h"
echo "=== kernel source: 0xfd ioctl / hmfs ioctl ==="
ls "$K/fs/hmfs" | head -40
grep -rnE "_IO(W|R|WR)?\('|_IOWR\(" "$K/fs/hmfs"/*.h 2>/dev/null | head -20
echo "=== f2fs ioctls ==="
grep -rnE '_IO\(|_IOW\(|_IOR\(|_IOWR\(' "$K/include/uapi/linux/fscrypt.h" | head -30
