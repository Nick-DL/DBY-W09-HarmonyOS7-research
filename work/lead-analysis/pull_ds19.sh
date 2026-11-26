#!/bin/bash
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds19
mkdir -p "$OUT"
for f in h7-snap-ds.txt h7-kmsg-ds.txt h7hook.log hilog.txt; do
  "$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/$f 2>/dev/null || cat /cache/$f'" > "$OUT/$f" 2>/dev/null || true
done
ls -l "$OUT" | head -8
python3 - "$OUT/h7-snap-ds.txt" <<'PY'
import sys, pathlib, re
b = pathlib.Path(sys.argv[1]).read_bytes().replace(b"\x00", b"").decode("latin1","replace")
blocks = b.split("=== MOUNTS ===")
print("snapshots:", len(blocks)-1)
for idx in (len(blocks)-2, len(blocks)-1):
    blk = blocks[idx]
    print(f"\n########## snapshot {idx} ##########")
    secs = re.split(r"=== (PID1 COMM|PID1 WCHAN|PID1 KSTACK|PID1 STATUS|LOADAVG) ===", blk)
    for j in range(1, len(secs), 2):
        name = secs[j]; body = secs[j+1]
        print(f"--- {name} ---")
        lines = [l for l in body.splitlines() if l.strip()]
        for l in lines[:18]:
            print("   ", l[:200])
PY
