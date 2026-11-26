#!/bin/bash
# Gather the remaining facts for the task-7 report sections.
set -u
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
SRC=/var/tmp/matepad11-kernel4-h7src
echo '=== fs/hmfs inventory ==='
echo "c files: $(find "$SRC/fs/hmfs" -name '*.c' | wc -l)"
echo "total C lines: $(cat "$SRC"/fs/hmfs/*.c 2>/dev/null | wc -l)"
echo "objects in hmfs-y: $(grep -c 'hmfs-y' "$SRC/fs/hmfs/Makefile")"
echo
echo '=== HMFS feasibility log key lines ==='
grep -E 'HMFS_BUILD_EXIT_CODE|^CONFIG_HMFS|^CONFIG_MAS_' "$ROOT/work/kernel-h7-port/logs/hmfs-feasibility.log" | head -20
grep -E 'error:' "$ROOT/work/kernel-h7-port/logs/hmfs-feasibility.log" | head -10
echo
echo '=== H7 config references to dma_heap (initramfs / etc) ==='
E=/var/tmp/wki-probe/h7-etc
grep -rn 'dma_heap' "$E" 2>/dev/null | head -20
echo '--- init binary strings ---'
strings -a /var/tmp/wki-probe/initbin | grep -E 'dma_heap|/dev/dma' | head -10
echo '--- vendor cfg from wki-selected ---'
grep -rn 'dma_heap' "$ROOT/work/wki-selected" 2>/dev/null | head -10
echo
echo '=== DBY config: dma-buf/ION/heap relevant ==='
grep -E 'CONFIG_(DMA_SHARED_BUFFER|ION|DMABUF|DMA_HEAP|SYSTEM_HEAP|CMA|DMABUF_HEAPS)' "$ROOT/outputs/baseline-20261107/kernel.config" | head -25
echo
echo '=== DBY source: existing dma-buf heaps? ==='
ls "$SRC/drivers/dma-buf/" 2>/dev/null
echo
echo '=== kernel rebuild artifact hashes ==='
cd "$ROOT/outputs/kernel-h7-port" && sha256sum Image.gz System.map kernel.config Module.symvers 2>/dev/null
