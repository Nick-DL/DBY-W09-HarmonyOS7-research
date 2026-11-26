#!/usr/bin/env python3
"""Search C8 logs for second-stage init behaviour / fatal reason."""
import sys, pathlib, re

def load(path):
    b = pathlib.Path(path).read_bytes()
    t = b.replace(b"\x00", b"\n").decode("utf-8", "replace")
    return [l for l in t.split("\n") if l.strip()]

pat = re.compile(r"(startup_failed|ExecReboot|InitParam|param service|InitSysAdj|SystemConfig|SystemInit|second.stage|LoadSpecialParam|default_param|SELinux|selinux|access_token|ueventd|hguard|poweroff|reboot\b|panic|init:|\[1:init\]|INIT_LOG|InitLoadParam|ReadConfig|Prelink|PostInit|MountBasic|/dev/kmsg|MountFstab|fstab)", re.I)

for path in sys.argv[1:]:
    lines = load(path)
    print(f"===== {path} lines={len(lines)}")
    hits = [(i, l) for i, l in enumerate(lines) if pat.search(l)]
    print(f"hits={len(hits)}")
    for i, l in hits[-150:]:
        print(f"{i:6d}: {l[:250]}")
    print("=== TAIL 30 ===")
    for l in lines[-30:]:
        print(l[:250])
