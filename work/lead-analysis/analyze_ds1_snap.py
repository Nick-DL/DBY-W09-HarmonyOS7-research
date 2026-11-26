#!/usr/bin/env python3
"""Analyze ds1 snapshots + ds log for progress/fatal point."""
import pathlib, re
OUT = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds1")

snap = (OUT / "h7-snap-ds.txt").read_bytes().replace(b"\x00", b"\n").decode('utf-8', 'replace')
blocks = snap.split("=== MOUNTS ===")
print(f"snapshots: {len(blocks)-1}")
for i, blk in enumerate(blocks[1:]):
    mnt = blk.split("=== PID1 COMM ===")[0]
    comm = re.search(r"=== PID1 COMM ===\s*\n?\s*(\S*)", blk)
    cmd = re.search(r"=== PID1 CMDLINE ===\s*\n?\s*([^\n]*)", blk)
    state = re.search(r"State:\s*(\S+)", blk)
    n_mnt = len([l for l in mnt.splitlines() if l.strip()])
    key = " ".join(l.split()[1] for l in mnt.splitlines() if len(l.split()) > 2)[:260]
    print(f"--- snap {i}: comm={comm.group(1) if comm else '?'} state={state.group(1) if state else '?'} mounts={n_mnt}")
    print("    ", key)

log = (OUT / "h7-ds.log").read_bytes().replace(b"\x00", b"\n").decode('utf-8', 'replace')
lines = [l.strip() for l in log.splitlines() if l.strip()]
print(f"\n=== h7-ds.log lines={len(lines)} ===")
pat = re.compile(r"(startup_failed|ExecReboot|reboot|panic|fatal|Fatal|ERROR|Error|failed|Failed|service|Service|crash)", re.I)
hits = [(i, l) for i, l in enumerate(lines) if pat.search(l)]
print(f"hits={len(hits)}")
for i, l in hits[-120:]:
    print(f"{i:6d}: {l[:250]}")
print("=== TAIL 25 ===")
for l in lines[-25:]:
    print(l[:250])
