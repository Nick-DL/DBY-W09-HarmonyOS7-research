#!/usr/bin/env python3
"""Analyze C6 kmsg for second-stage init logs / fatal reason."""
import sys, pathlib, re
p = pathlib.Path(sys.argv[1])
lines = p.read_text('utf-8', 'replace').splitlines()
print(f"lines={len(lines)}")
keys = re.compile(r'(startup_failed|ExecReboot|InitParam|param service|param_service|panic|InitSysAdj|SystemConfig|SystemInit|second.stage|LoadSpecialParam|default_param|SELinux|selinux|access_token|ueventd|init:|\[1:init\]|hguard|poweroff|reboot)', re.I)
hits = [(i, l) for i, l in enumerate(lines) if keys.search(l)]
print(f"hits={len(hits)}")
for i, l in hits:
    print(f"{i:6d}: {l[:240]}")
print("=== TAIL 40 ===")
for l in lines[-40:]:
    print(l[:240])
