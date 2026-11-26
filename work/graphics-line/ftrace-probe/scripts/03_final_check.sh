#!/bin/bash
# task-24 final: recompile smoke, parser self-test, tree check.
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
D=$P/work/graphics-line/ftrace-probe
EV=$D/evidence
mkdir -p "$EV" /tmp/ft_sample
cp "$D/analysis/sample-ftrace-lines.txt" /tmp/ft_sample/ftrace-last.txt
cp "$D/analysis/sample-kmsg-tail.txt" /tmp/ft_sample/kmsg-tail.txt
{
echo "=== compile smoke ($(date -u +%FT%TZ)) ==="
clang --target=aarch64-linux-gnu -nostdlib -ffreestanding -fno-builtin \
  -fno-stack-protector -fno-pic -O1 -Wall -Wextra -Wno-unused-parameter \
  -I "$D/patch" -c "$D/scripts/ft_compile_smoke.c" -o /tmp/ft_smoke.o 2>&1
echo "COMPILE_EXIT=$?"
[ -f /tmp/ft_smoke.o ] && aarch64-linux-gnu-ld -static -e _start -o /tmp/ft_smoke.elf /tmp/ft_smoke.o 2>&1 && echo "LINK_EXIT=$?"
[ -f /tmp/ft_smoke.elf ] && aarch64-linux-gnu-size /tmp/ft_smoke.elf 2>/dev/null
echo
echo '=== parser self-test (synthetic sample) ==='
python3 "$D/analysis/parse_ftrace.py" /tmp/ft_sample --out /tmp/ft_sample --last-n 50 2>&1
} > "$EV/03-final-check.txt" 2>&1
echo "wrote $EV/03-final-check.txt"
echo '--- tree ---'
find "$D" -maxdepth 3 -type f | sed "s#$D/##" | sort
