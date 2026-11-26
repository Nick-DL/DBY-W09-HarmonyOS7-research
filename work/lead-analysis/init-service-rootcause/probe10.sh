#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
INIT=$D/work/userspace-audit/elf/system/bin/init
O=$D/work/lead-analysis/init-service-rootcause
echo "=== exported symbols with size around 0x5c000-0x66000 ==="
readelf -sW "$INIT" | awk '$4=="FUNC" && $7!="UND" {print $2, $3, $8}' | sort | awk 'strtonum("0x"$1) >= 0x5c000 && strtonum("0x"$1) <= 0x67000 {print}'
echo
echo "=== find StopAllServices function start (near 0x63b50) ==="
readelf -sW "$INIT" | awk '$4=="FUNC" && $7!="UND" {print $2, $3, $8}' | sort | awk 'strtonum("0x"$1) <= 0x63b50' | tail -3
echo
echo "=== callers of StopAllServices command registration + callers of function 0x63230? ==="
grep -nE 'bl\s+0x63[0-9a-f]{3}' "$D/work/userspace-audit/work-disasm/init.dis.txt" | awk '{print $2}' | sort | uniq -c | sort -rn | head -20
