#!/usr/bin/env python3
"""H7 init: locate functions around SERVICE_ATTR_INVALID-relevant strings.
Uses existing disassembly work/userspace-audit/work-disasm/init.dis.txt + ELF string vaddrs.
Outputs annotated contexts to work/lead-analysis/init-service-rootcause/.
"""
import re, subprocess, os, sys

ROOT = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09"
ELF = ROOT + "/work/userspace-audit/elf/system/bin/init"
DIS = ROOT + "/work/userspace-audit/work-disasm/init.dis.txt"
OUT = ROOT + "/work/lead-analysis/init-service-rootcause"

def sections(elf):
    out = subprocess.run(["readelf", "-SW", elf], capture_output=True, text=True).stdout
    secs = []
    for line in out.splitlines():
        m = re.match(r"\s*\[\s*\d+\]\s+(\S+)\s+(\S+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)", line)
        if m and m.group(2) != "NOBITS":
            secs.append((m.group(1), int(m.group(3), 16), int(m.group(4), 16), int(m.group(5), 16)))
    return secs

def all_strings(elf):
    secs = sections(elf); data = open(elf, "rb").read(); res = []
    i, n = 0, len(data)
    while i < n:
        if 32 <= data[i] < 127:
            j = i
            while j < n and 32 <= data[j] < 127: j += 1
            if j - i >= 3:
                for name, addr, off, size in secs:
                    if off <= i < off + size:
                        res.append((addr + (i - off), data[i:j].decode("ascii", "replace"), name))
                        break
            i = j
        else: i += 1
    return res

def parse_dis(path):
    insns, labels = [], {}
    for line in open(path, encoding="utf-8", errors="replace"):
        m = re.match(r"^([0-9a-f]{8,16}) <([^>]+)>:\s*$", line)
        if m: labels[int(m.group(1), 16)] = m.group(2); continue
        m = re.match(r"\s*([0-9a-fA-F]+):\s+(.*)$", line)
        if m: insns.append((int(m.group(1), 16), m.group(2).strip()))
    return insns, labels

def main():
    strings = all_strings(ELF)
    insns, labels = parse_dis(DIS)
    lab_sorted = sorted(labels.items())
    def label_for(addr):
        best = None
        for a, n in lab_sorted:
            if a <= addr: best = (a, n)
            else: break
        return best
    # target patterns
    pats = ["ServiceStart invalid", "IsServiceInvalid", "pathArgs", "Failed to get uid for service",
            "Failed to get gid for service", "Failed to get setuid flag for service",
            "Failed to get cgroup for service", "Failed to get sandbox for service",
            "setuid value is false", "Parse sandbox cfg", "Invalid service info",
            "OnDemand", "on demand", "on-demand", "Invalid socket", "ServiceStart starting"]
    targets = []
    for va, s, sec in strings:
        for p in pats:
            if p.lower() in s.lower():
                targets.append((va, s)); break
    # xref scan
    adrp = {}
    xrefs = {}  # target -> [idx]
    tset = {va for va, _ in targets}
    for i, (a, t) in enumerate(insns):
        m = re.match(r"adrp\s+x(\d+), 0x([0-9a-f]+)$", t)
        if m: adrp[m.group(1)] = int(m.group(2), 16); continue
        m = re.match(r"add\s+x(\d+), x(\d+), #0x([0-9a-f]+)$", t)
        if m and m.group(2) in adrp:
            va = adrp[m.group(2)] + int(m.group(3), 16)
            if va in tset:
                xrefs.setdefault(va, []).append(i)
    out = []
    for va, s in targets:
        if va not in xrefs: continue
        for i in xrefs[va]:
            a = insns[i][0]
            lb = label_for(a)
            out.append(f"\n=== STR {s!r} @0x{va:x}  xref @0x{a:x} in <{lb[1]}>+0x{a-lb[0]:x}")
            for j in range(max(0, i - 25), min(len(insns), i + 8)):
                ann = ""
                m = re.match(r"bl\s+0x([0-9a-f]+)", insns[j][1])
                if m:
                    tgt = int(m.group(1), 16)
                    ann = f"   ; CALL {labels.get(tgt, hex(tgt))}"
                out.append(f"   {insns[j][0]:08x}: {insns[j][1]}{ann}")
    open(os.path.join(OUT, "init-service-invalid-xrefs.txt"), "w").write("\n".join(out) + "\n")
    print(f"targets={len(targets)} xref_strings={len(xrefs)} output_lines={len(out)}")
    # also list all orr #0x1 sites (candidate attribute |= INVALID)
    orr_sites = []
    for a, t in insns:
        if re.match(r"orr\s+w\d+, w\d+, #0x1$", t):
            lb = label_for(a)
            orr_sites.append((a, lb))
    with open(os.path.join(OUT, "init-orr-1-sites.txt"), "w") as f:
        for a, lb in orr_sites:
            f.write(f"0x{a:x}  <{lb[1] if lb else '?'}>+0x{a-lb[0]:x}\n")
    print(f"orr #1 sites: {len(orr_sites)}")

if __name__ == "__main__":
    main()
