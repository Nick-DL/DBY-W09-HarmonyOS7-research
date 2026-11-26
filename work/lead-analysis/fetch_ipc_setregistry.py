#!/usr/bin/env python3
"""Fetch OH ipc_process_skeleton.cpp and print SetRegistryObject / binder bits."""
import urllib.request, re, sys
url = "https://raw.giteeusercontent.com/openharmony/communication_ipc/raw/master/ipc/native/src/core/framework/source/ipc_process_skeleton.cpp"
try:
    data = urllib.request.urlopen(url, timeout=60).read().decode("utf-8", "replace")
except Exception as e:
    print("fetch failed:", e); sys.exit(1)
open("/tmp/ipc_process_skeleton.cpp", "w").write(data)
lines = data.splitlines()
for i, l in enumerate(lines):
    if "SetRegistryObject" in l or "BINDER_SET_CONTEXT_MGR" in l or "binder_ioctl" in l.lower():
        lo = max(0, i - 6); hi = min(len(lines), i + 30)
        print(f"\n===== around line {i+1} =====")
        for k in range(lo, hi):
            print(f"{k+1:5d} {lines[k]}")
