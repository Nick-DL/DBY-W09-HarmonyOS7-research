#!/bin/bash
# Pull ds12 logs and search for startup_failed / reboot markers.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds12
mkdir -p "$OUT"
for f in hilog.bin hilog.txt h7-kmsg-ds.txt h7-snap-ds.txt; do
  "$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/$f'" > "$OUT/$f" 2>/dev/null || true
done
ls -l "$OUT" | head -8
python3 - "$OUT" <<'PY'
import sys, pathlib, re
OUT = pathlib.Path(sys.argv[1])
for name in ["hilog.txt", "h7-kmsg-ds.txt"]:
    b = (OUT / name).read_bytes().replace(b'\x00', b'\n').decode('latin1')
    lines = [l for l in b.splitlines() if l.strip()]
    print(f"===== {name}: {len(lines)} lines")
    pat = re.compile(r"(startup_failed|ExecReboot|reboot|panic|selinux|SELinux|param service|InitParam|loadPolicy|policy)", re.I)
    hits = [l for l in lines if pat.search(l)]
    print("hits:", len(hits))
    for l in hits[-40:]:
        print("  ", l[:240])
    print("--- last 12 lines")
    for l in lines[-12:]:
        print("  ", l[:240])
PY
