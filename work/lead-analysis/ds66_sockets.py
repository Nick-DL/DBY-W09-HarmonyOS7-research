#!/usr/bin/env python3
import pathlib, re
p = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds66/sn66.txt")
b = p.read_bytes().replace(b"\x00", b"").decode("latin1", "replace")
secs = re.split(r"=== MOUNTS ===", b)
last = None
for sec in secs[1:]:
    if "=== PID1 FDS ===" in sec and "=== NET UNIX ===" in sec:
        last = sec
if not last:
    print("no combined snapshot"); raise SystemExit
fds = {}
for m in re.finditer(r"FD (\d+) -> (\S+)", last):
    fds[int(m.group(1))] = m.group(2)
print("PID1 fds:")
for k, v in sorted(fds.items()):
    print(f"  fd {k:2d} -> {v}")

unix = {}
for line in last.splitlines():
    line = line.strip()
    if not line or line.startswith("Num"):
        continue
    if not re.match(r"^[0-9a-fA-F]+:", line):
        continue
    parts = line.split()
    if len(parts) < 7:
        continue
    inode = parts[6]
    path = " ".join(parts[7:]) if len(parts) > 7 else ""
    unix[inode] = (parts[3], parts[4], parts[5], path)

print("\n=== init socket fds mapped ===")
for fd, target in sorted(fds.items()):
    m = re.match(r"socket:\[(\d+)\]", target)
    if not m:
        continue
    inode = m.group(1)
    info = unix.get(inode)
    print(f"fd {fd:2d} inode {inode}: {info}")

print("\n=== unix table entries ===")
for inode, info in sorted(unix.items(), key=lambda kv: int(kv[0])):
    print(f"inode {inode}: flags={info[0]} type={info[1]} st={info[2]} path={info[3]}")
