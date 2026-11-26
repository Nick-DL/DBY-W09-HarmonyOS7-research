#!/bin/bash
set -u
E=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
O=$D/evidence/init-re
I=$E/system/bin/init
IE=$E/ramdisk/bin/init_early
LIB=$E/system/lib/ld-musl-aarch64.so.1
echo "=== strings: ohos.boot.hardware in init/init_early ==="
strings -a -t x -n 6 "$I" | grep -E 'ohos\.boot\.|hardware|fstab' | head -40
echo "--- init_early"
strings -a -t x -n 6 "$IE" | grep -E 'ohos\.boot\.|hardware|fstab' | head -40
echo
echo "=== LogInit 0x50cc0 ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x50cc0 --stop-address=0x50de8 "$I" 2>/dev/null | head -120
echo
echo "=== helper 0x68210 (called with /dev/__parameters__/) ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x68210 --stop-address=0x686ac "$I" 2>/dev/null > "$O/init-func-68210.txt"
grep -E 'bl\s|adrp|; STR' "$O/init-func-68210.txt" | head -40
echo
echo "=== libc InitParamWorkSpace 0x206a08 ==="
readelf -sW "$LIB" | grep -E 'InitParamWorkSpace' 
python3 - "$I" "$IE" "$LIB" <<'EOF'
import sys, re, subprocess
for elf,start,end,tag in [(sys.argv[3],0x206a08,0x206e70,"libc-InitParamWorkSpace")]:
    dis=subprocess.run(["llvm-objdump","-d","--no-show-raw-insn","--start-address=%d"%start,"--stop-address=%d"%end,elf],capture_output=True,text=True).stdout
    out=open("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/init-re/%s.txt"%tag,"w")
    out.write(dis); out.close()
    calls=sorted(set(re.findall(r"bl\s+0x[0-9a-f]+ <([^>]+)>",dis)))
    print(tag,"calls:",calls)
    # rodata strings referenced
    strs=sorted(set(re.findall(r"; STR (.*)",dis)))
    print(tag,"strings:",strs[:60])
EOF
echo
echo "=== init strings for signal/reap/panic/crash handler ==="
strings -a -t x -n 5 "$I" | grep -iE 'SignalInit|crash_handler|ServiceReap|critical service|process exit|Watchdog|watchdog|sd_set|GetKeyring|keyring' | head -40
