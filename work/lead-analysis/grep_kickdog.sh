#!/bin/bash
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs
for f in "$D"/graphics-line-ds11*/h7-kmsg-ds.txt "$D"/graphics-line-ds109/h7-kmsg-ds.txt "$D"/graphics-line-ds110/h7-kmsg-ds.txt; do
  [ -f "$f" ] || continue
  echo "== $f"
  grep -a -E 'Kickdog|kickdog' "$f" | tail -6
done
