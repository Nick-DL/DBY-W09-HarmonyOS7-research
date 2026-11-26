#!/bin/bash
S=/var/tmp/w10sys/system/lib64
STUB=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/harness-v2/build/ds100/initramfs/libload_policy_stub.so
echo "=== real libload_policy ==="
ls -l "$S/libload_policy.z.so" 2>/dev/null || find /var/tmp/w10sys -name 'libload_policy*' | head
echo "=== real dynamic symbols ==="
readelf -Ws "$S/libload_policy.z.so" 2>/dev/null | grep -E 'FUNC|OBJECT' | awk '{print $8}' | grep -v '^$' | sort -u | head -30
echo "=== stub dynamic symbols ==="
readelf -Ws "$STUB" 2>/dev/null | grep -E 'FUNC|OBJECT' | awk '{print $8}' | grep -v '^$' | sort -u | head -30
echo "=== stub size/type ==="
file "$STUB"
