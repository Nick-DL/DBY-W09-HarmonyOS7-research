#!/usr/bin/env python3
"""ds40: analyze CHILD_STACKS snapshots (stuck sub-init / services) + hilog traffic."""
import pathlib, re
base = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds40")

# --- child stacks ---
b = (base / "h7-snap-ds.txt").read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
blocks = re.split(r"=== CHILD_STACKS ===\n", b)
print("CHILD_STACKS sections:", len(blocks) - 1)
for idx, blk in enumerate(blocks[1:], start=1):
    seg = blk.split("=== MOUNTS ===")[0]
    lines = seg.splitlines()
    # find chipset_init or non-zombie entries
    interesting = [l for l in lines if l.startswith("CH ")]
    print(f"\n##### stack snapshot {idx}: {len(interesting)} children")
    for l in interesting:
        print("  ", l[:180])
    for i, l in enumerate(lines):
        if l.startswith("CH ") and "chipset" in l:
            for k in range(i + 1, min(i + 12, len(lines))):
                print("     ", lines[k][:200])
            break
    if idx >= 4:
        break

# --- hilog traffic ---
print("\n\n=== hilog text: interesting lines ===")
h = (base / "hilog.txt").read_bytes().replace(b"\x00", b"\n").decode("latin1", "replace")
s = "".join(ch if 32 <= ord(ch) < 127 else "\n" for ch in h)
lines = [l for l in s.splitlines() if len(l) >= 6]
kws = ["start", "Start", "service", "Service", "boot", "Boot", "fail", "Fail",
       "error", "Error", "init", "Init", "samgr", "foundation", "hilog", "param", "PARAM"]
hits = [l for l in lines if any(k in l for k in kws)]
print("printable lines:", len(lines), "hits:", len(hits))
for l in hits[-80:]:
    print("  ", l[:190])
