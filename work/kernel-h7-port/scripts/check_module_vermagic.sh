#!/bin/bash
# Compare vermagic of the OEM vendor modules in the baseline backup with the
# rebuilt modules from the compilecheck archive.
B=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107
C=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/kernel-compilecheck-20261107
echo '=== stock vendor modules (baseline) ==='
for f in "$B"/vendor-modules/*.ko; do
  printf '%-24s ' "$(basename "$f")"
  strings -a "$f" | grep -m1 '^vermagic=' || echo '(no vermagic)'
done
echo
echo '=== compilecheck rebuilt modules ==='
for f in "$C"/modules/*.ko; do
  printf '%-24s ' "$(basename "$f")"
  strings -a "$f" | grep -m1 '^vermagic=' || echo '(no vermagic)'
done
echo
echo '=== modinfo of stock lcd.ko (first lines) ==='
modinfo "$B/vendor-modules/lcd.ko" 2>/dev/null | head -12 || true
