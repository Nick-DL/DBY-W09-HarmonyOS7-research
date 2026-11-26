#!/bin/bash
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/mini-init-design/scripts/param-ipc-survey.txt
exec > "$OUT" 2>&1
SYS=/var/tmp/w10sys
echo "### /dev/__parameters__ references in init and libs ###"
grep -rl '__parameters__' $SYS/system/bin/ $SYS/system/lib64/*.z.so $SYS/system/lib64/chipset-sdk-sp/*.z.so 2>/dev/null | head -20
echo
echo "### param ioctl / mmap hints in libbegetutil ###"
for lib in libbegetutil.z.so libsystemparam.z.so libinit_stub_empty.so; do
  for d in $SYS/system/lib64 $SYS/system/lib64/chipset-sdk-sp $SYS/system/lib64/full; do
    [ -f "$d/$lib" ] || continue
    echo "--- $d/$lib ---"
    strings -a "$d/$lib" | grep -E '__parameters__|PARAM_|paramservice|param_workspace|/dev/unix|PARAM_WORKSPACE|param' | sort -u | head -30
    break
  done
done
echo
echo "### init param-related strings ###"
strings -a $SYS/system/bin/init | grep -E '__parameters__|paramservice|param_workspace|ParamWorkspace|PARAM_WORKSPACE|ohos.ctl|startup.service.ctl|bootevent' | sort -u | head -40
echo
echo "### param CLI strings ###"
strings -a $SYS/system/bin/param | grep -E '__parameters__|paramservice|set|get|wait|watch' | sort -u | head -30
echo
echo "### any param device nodes in donor fs ###"
ls -la $SYS/dev/__parameters__ $SYS/system/etc/init/*.para 2>/dev/null | head
echo
echo "### donor ueventd param usage strings ###"
strings -a $SYS/system/bin/ueventd | grep -E '__parameters__|paramservice|startup.uevent|GetParameter|SystemReadParam' | sort -u | head -20
echo
echo "### /dev/__parameters__ presence in DBY running kernel? (from baseline proc/dev listing if captured) ###"
grep -rl '__parameters__' /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs 2>/dev/null | head -10
echo DONE
