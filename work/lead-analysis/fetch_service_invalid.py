#!/usr/bin/env python3
import urllib.request
url = "https://raw.giteeusercontent.com/openharmony/startup_init/raw/master/services/init/standard/init_common_service.c"
try:
    d = urllib.request.urlopen(url, timeout=60).read().decode("utf-8", "replace")
except Exception as e:
    print("fetch fail:", e); raise SystemExit
open("/tmp/init_common_service.c", "w").write(d)
lines = d.splitlines()
print("total lines:", len(lines))
print("=== lines 620-700 ===")
for i in range(619, min(700, len(lines))):
    print(f"{i+1:5d}: {lines[i]}")
print("\n=== IsServiceInvalid definition ===")
start = d.find("IsServiceInvalid")
print(d[max(0, start-200): start+1500])
