#!/bin/bash
# Pull ds13 hilog (1.3MB spam) and analyze repeating patterns / tail.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds13
mkdir -p "$OUT"
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/hilog.bin'" > "$OUT/hilog.bin" 2>/dev/null || true
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/hilog.txt'" > "$OUT/hilog.txt" 2>/dev/null || true
ls -l "$OUT/hilog.bin" "$OUT/hilog.txt" 2>/dev/null
python3 - "$OUT/hilog.txt" <<'PY'
import sys, pathlib, re, collections
b = pathlib.Path(sys.argv[1]).read_bytes().replace(b'\x00', b'\n').decode('latin1')
lines = [l for l in b.splitlines() if l.strip()]
print("lines", len(lines))
# find repeated tail patterns
tail = lines[-200:]
print("=== last 80 lines ===")
for l in lines[-80:]:
    print(l[:250])
print("=== common substrings in last 500 lines ===")
cnt = collections.Counter()
for l in lines[-500:]:
    m = re.findall(r'[A-Za-z_][A-Za-z0-9_.:\[\]]{6,}', l)
    for w in m[:6]:
        cnt[w] += 1
for w, c in cnt.most_common(30):
    print(c, w)
PY
