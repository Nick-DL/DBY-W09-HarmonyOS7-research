#!/bin/bash
set -u
INIT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf/system/bin/init
O=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/init-service-rootcause
dump() { echo "######## $1 0x$2-0x$3"; llvm-objdump -d --no-show-raw-insn --start-address=0x$2 --stop-address=0x$3 "$INIT" 2>/dev/null; echo; }
{
dump "parse-common-err" 60900 60a60
dump "parse-early" 60800 60920
dump "parse-mid" 61340 61420
dump "parse-setuid-branch" 61800 61880
dump "parse-okpath" 61960 61a60
dump "parse-conv" 61e00 61f00
dump "ondemand-crit-conflict" 61c80 61d40
dump "setuid-false-log" 61d18 61dc0
} > "$O/init-parse-dumps.txt"
wc -l "$O/init-parse-dumps.txt"
grep -nE '^########|bl\s|orr|str\s+w[0-9]+, \[x19|ldr\s+w[0-9]+, \[x19|tbz|tbnz|cbz|cbnz' "$O/init-parse-dumps.txt" | head -200
