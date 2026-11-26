#!/usr/bin/env python3
"""Search ds18 hilog for init progress / boot-timeout related messages."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds18/hilog.txt")
b = p.read_bytes().decode("latin1", "replace")
s = "".join(ch if 32 <= ord(ch) < 127 else "\n" for ch in b)
lines = [l for l in s.splitlines() if len(l) >= 6]
print("printable lines:", len(lines))
keys = ["timeout", "Timeout", "boot", "Boot", "fail", "Fail", "ServiceStart",
        "StartService", "execv", "trigger", "appspawn", "hdcd", "StorageDaemon",
        "reboot", "Reboot", "watchdog", "hguard", "kickdog", "stage"]
hits = []
for l in lines:
    if any(k in l for k in keys):
        hits.append(l)
print("hits:", len(hits))
for l in hits[-120:]:
    print(" ", l[:200])
