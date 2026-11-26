#!/usr/bin/env python3
"""ds49: inspect last kernel log lines and any reboot/panic/bootfail hints."""
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds49/h7-kmsg-ds.txt")
b = p.read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
ls = [l for l in b.splitlines() if l.strip()]
def ts(l):
    m = re.match(r"\d+,\d+,(\d+),", l)
    return int(m.group(1)) / 1e6 if m else -1
print("lines:", len(ls), "first/last ts:", ts(ls[0]), ts(ls[-1]))
print("\n=== last 20 lines ===")
for l in ls[-20:]:
    print(f"{ts(l):8.2f} {l[l.find(']')+1:][:200]}")
print("\n=== reboot/bootfail/panic/hwboot/fail hints (unique) ===")
seen = set()
for l in ls:
    low = l.lower()
    if any(k in low for k in ["reboot", "reboot_now", "exec_reboot", "bootfail", "hwboot", "panic", "shutdown", "sysrq", "warm reset"]):
        core = l[l.find("]")+1:][:160]
        if core in seen:
            continue
        seen.add(core)
        print(f"{ts(l):8.2f} {core}")
        if len(seen) > 60:
            break
