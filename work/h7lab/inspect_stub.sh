#!/bin/bash
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
STUB=$P/work/harness-v2/build/ds100/initramfs/libload_policy_stub.so
echo "=== find stub source in repo ==="
grep -rln 'load_policy_stub\|SetSelinuxKmsgLevel' "$P/work" --include='*.c' --include='*.h' --include='*.sh' 2>/dev/null | head -10
echo
echo "=== stub disassembly: LoadPolicy ==="
llvm-objdump -d --no-show-raw-insn "$STUB" 2>/dev/null | grep -A15 '<LoadPolicy>' | head -20
echo "=== all stub funcs ==="
readelf -Ws "$STUB" | awk '$4=="FUNC" && $7!="UND"{print $2,$3,$8}' | head -20
