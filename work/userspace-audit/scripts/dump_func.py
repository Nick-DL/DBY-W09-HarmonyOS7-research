#!/usr/bin/env python3
"""Dump a function (by start addr) with call/string annotations, for OHOS init binaries."""
import re, subprocess, sys, os

BASE = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit"
DIS = os.path.join(BASE, "work-disasm")
ELF = os.path.join(BASE, "elf")
OUT = os.path.join(BASE, "evidence/init-re")

def sections(elf):
    out = subprocess.run(["readelf", "-SW", elf], capture_output=True, text=True).stdout
    secs = []
    for line in out.splitlines():
        m = re.match(r"\s*\[\s*\d+\]\s+(\S+)\s+(\S+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)", line)
        if m and m.group(2) != "NOBITS":
            secs.append((m.group(1), int(m.group(3), 16), int(m.group(4), 16), int(m.group(5), 16)))
    return secs

def strings_map(elf):
    secs = sections(elf)
    data = open(elf, "rb").read()
    res = {}
    i, n = 0, len(data)
    while i < n:
        if 32 <= data[i] < 127:
            j = i
            while j < n and 32 <= data[j] < 127:
                j += 1
            if j - i >= 3:
                for name, addr, soff, size in secs:
                    if soff <= i < soff + size:
                        res[addr + (i - soff)] = (data[i:j].decode("ascii", "replace"), name)
                        break
            i = j
        else:
            i += 1
    return res

def parse_dis(path):
    insns, labels = [], []
    cur = None
    for line in open(path, encoding="utf-8", errors="replace"):
        m = re.match(r"^([0-9a-f]{8,16}) <([^>]+)>:\s*$", line)
        if m:
            cur = m.group(2)
            labels.append((int(m.group(1), 16), cur))
            continue
        m = re.match(r"\s*([0-9a-fA-F]+):\s+(.*)$", line)
        if m:
            insns.append([int(m.group(1), 16), m.group(2).strip()])
    return insns, labels

def split_functions(insns):
    starts = [insns[0][0]]
    for i in range(1, len(insns)):
        prev = insns[i - 1][1]
        if prev == "ret" or prev.startswith("brk") or prev.startswith("b\t") and False:
            starts.append(insns[i][0])
    starts = sorted(set(starts))
    return starts

def main():
    name = sys.argv[1]
    start = int(sys.argv[2], 16)
    maxn = int(sys.argv[3]) if len(sys.argv) > 3 else 4000
    elf = os.path.join(ELF, "system/bin/init") if name == "init" else os.path.join(ELF, "ramdisk/bin/init_early")
    disf = os.path.join(DIS, name + ".dis.txt")
    insns, labels = parse_dis(disf)
    starts = split_functions(insns)
    strmap = strings_map(elf)
    labmap = dict(labels)
    # find index of start
    idx = None
    for i, (a, t) in enumerate(insns):
        if a == start:
            idx = i
            break
    if idx is None:
        print("addr not found; candidates near:", [hex(a) for a, n in labels if n and 'ExecReboot' in n])
        return
    # find end: next function start after start
    nxt = [s for s in starts if s > start]
    end = nxt[0] if nxt else start + 0x10000
    lines = []
    calls = []
    i = idx
    adrp = {}
    count = 0
    while i < len(insns) and insns[i][0] < end and count < maxn:
        a, t = insns[i]
        note = ""
        m = re.match(r"adrp\s+x(\d+), 0x([0-9a-fA-F]+)$", t)
        if m:
            adrp[m.group(1)] = int(m.group(2), 16)
        m = re.match(r"add\s+x(\d+), x(\d+), #0x([0-9a-fA-F]+)$", t)
        if m and m.group(2) in adrp:
            val = adrp[m.group(2)] + int(m.group(3), 16)
            if val in strmap:
                note = f"  ; STR {strmap[val][0]!r}"
        m = re.match(r"bl\s+0x([0-9a-fA-F]+)(?:\s+<([^>]+)>)?", t)
        if m:
            tgt = int(m.group(1), 16)
            nm = m.group(2)
            if not nm:
                if tgt in labmap:
                    nm = labmap[tgt]
                else:
                    nm = f"sub_{tgt:x}"
            note += f"  ; CALL {nm}"
            calls.append((a, tgt, nm))
        lines.append(f"{a:08x}: {t}{note}")
        i += 1
        count += 1
    out = os.path.join(OUT, f"func-{name}-{start:x}.txt")
    open(out, "w").write("\n".join(lines) + "\n")
    print(f"dumped {len(lines)} insns -> {out}")
    uniq = []
    seen = set()
    for a, tgt, nm in calls:
        if (tgt, nm) in seen:
            continue
        seen.add((tgt, nm))
        uniq.append((a, tgt, nm))
    print("call order (all):")
    for a, tgt, nm in calls:
        print(f"  @0x{a:x} -> 0x{tgt:x} {nm}")

if __name__ == "__main__":
    main()
