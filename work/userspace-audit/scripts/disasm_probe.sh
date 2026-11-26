#!/bin/bash
set -u
E=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf
cd "$E"
for f in system/bin/init system/bin/hdf_devmgr system/bin/appspawn system/bin/key_enable \
         system/lib64/platformsdk/libipc_single.z.so system/lib64/libipc.dylib.so \
         system/lib64/libdbinder.z.so system/lib64/platformsdk/libtokenid_sdk.z.so \
         system/lib64/chipset-sdk-sp/libhdf_ipc_adapter.z.so system/lib64/chipset-sdk-sp/libhdf_utils.z.so \
         system/lib64/libkey_enable.z.so; do
  echo "######## $f"
  llvm-objdump -d --no-show-raw-insn "$f" 2>/dev/null > /tmp/dis.txt
  echo "  lines: $(wc -l < /tmp/dis.txt)"
  echo "  svc count: $(grep -cE 'svc' /tmp/dis.txt)"
  echo "  bl <ioctl> count: $(grep -cE 'bl.*<ioctl' /tmp/dis.txt)"
  echo "  bl <syscall> count: $(grep -cE 'bl.*<syscall' /tmp/dis.txt)"
  echo "  bl <open> / <mount> count: $(grep -cE 'bl.*<(open|openat|mount|umount2|mount_setattr|fsopen|fsmount|fspick|move_mount|openat2|open_tree)>' /tmp/dis.txt)"
  echo "  sample ioctl lines:"; grep -E 'bl.*<ioctl' /tmp/dis.txt | head -4
  echo "  sample openat/mount lines:"; grep -E 'bl.*<(openat|mount|umount2|fsopen|fsmount|move_mount|openat2|clone3)>' /tmp/dis.txt | head -4
done
