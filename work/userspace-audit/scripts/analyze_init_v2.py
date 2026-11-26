#!/usr/bin/env python3
"""v2: function-splitting + string-xref + call-site analysis for OHOS init binaries."""
import re, subprocess, sys, os, json

BASE = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit"
DIS = os.path.join(BASE, "work-disasm")
ELF = os.path.join(BASE, "elf")
OUT = os.path.join(BASE, "evidence/init-re")
os.makedirs(OUT, exist_ok=True)

def sections(elf):
    out = subprocess.run(["readelf", "-SW", elf], capture_output=True, text=True).stdout
    secs = []
    for line in out.splitlines():
        m = re.match(r"\s*\[\s*\d+\]\s+(\S+)\s+(\S+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)", line)
        if m and m.group(2) not in ("NOBITS",):
            secs.append((m.group(1), int(m.group(3), 16), int(m.group(4), 16), int(m.group(5), 16)))
    return secs

def all_strings_with_vaddr(elf):
    secs = sections(elf)
    data = open(elf, "rb").read()
    res = []
    i, n = 0, len(data)
    while i < n:
        if 32 <= data[i] < 127:
            j = i
            while j < n and 32 <= data[j] < 127:
                j += 1
            if j - i >= 4:
                s = data[i:j].decode("ascii", "replace")
                for name, addr, soff, size in secs:
                    if soff <= i < soff + size:
                        res.append((addr + (i - soff), s, name))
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
            insns.append([int(m.group(1), 16), m.group(2).strip(), cur])
    return insns, labels

def split_functions(insns):
    funcs = []
    start = 0
    for i in range(len(insns)):
        t = insns[i][1]
        if t in ("ret", "brk\t#0x1", "brk #0x1") or t.startswith("brk") or t == "pacibsp" and i > 0 and insns[i-1][1].startswith("b\t"):
            pass
    # simple: function starts at insn whose previous insn is ret/brk/br/b and current is prologue-looking
    starts = [insns[0][0]]
    prov = re.compile(r"^(pacibsp|stp\s+x29, x30|sub\s+sp, sp|mov\s+x29, sp|paciasp)$")
    for i in range(1, len(insns)):
        prev = insns[i - 1][1]
        if prev in ("ret",) or prev == "brk\t#0x1" or prev.startswith("brk"):
            starts.append(insns[i][0])
    # dedupe
    starts = sorted(set(starts))
    for k, s in enumerate(starts):
        e = starts[k + 1] if k + 1 < len(starts) else 0xffffffffffff
        funcs.append((s, e))
    return funcs

def imm(t):
    m = re.search(r"#(-?0x[0-9a-fA-F]+|-?\d+)", t)
    if not m:
        return None
    v = m.group(1)
    return int(v, 16) if v.lstrip("-").lower().startswith("0x") else int(v, 0)

def main():
    name = sys.argv[1] if len(sys.argv) > 1 else "init"
    patterns = sys.argv[2:] or [
        "startup_failed", "system reboot", "__parameters__", "InitParamService", "param service",
        "LoadRequiredFstab", "fstab", "selinux", "Selinux", "ExecReboot", "bbox",
        "Start init", "init_firststage", "init_secondstage", "reboot", "Load Security",
        "default_param", "Add node", "restorecon", "ueventd", "paramservice",
    ]
    elf = os.path.join(ELF, "system/bin/init") if name == "init" else os.path.join(ELF, "ramdisk/bin/init_early")
    disf = os.path.join(DIS, name + ".dis.txt")
    insns, labels = parse_dis(disf)
    funcs = split_functions(insns)
    print(f"{name}: {len(insns)} insns, {len(funcs)} funcs(split), {len(labels)} labels")

    # map addr -> instruction index
    addr2idx = {a: i for i, (a, t, l) in enumerate(insns)}
    # label map
    labmap = dict(labels)

    # string vaddrs
    strings = all_strings_with_vaddr(elf)
    by_pat = {}
    for va, s, sec in strings:
        for p in patterns:
            if p.lower() in s.lower():
                by_pat.setdefault(p, []).append((va, s, sec))

    # find ADRP+ADD xrefs for a target vaddr -> list of (insn index, reg)
    def xrefs_for(target):
        res = []
        adrp = {}
        for i, (a, t, l) in enumerate(insns):
            m = re.match(r"adrp\s+x(\d+), 0x([0-9a-fA-F]+)$", t)
            if m:
                adrp[m.group(1)] = (int(m.group(2), 16), i)
                continue
            m = re.match(r"add\s+x(\d+), x(\d+), #0x([0-9a-fA-F]+)$", t)
            if m:
                rd, rn, off = m.group(1), m.group(2), int(m.group(3), 16)
                if rn in adrp and i - adrp[rn][1] <= 10:
                    if adrp[rn][0] + off == target:
                        res.append(i)
        return res

    def func_of(idx):
        a = insns[idx][0]
        for s, e in funcs:
            if s <= a < e:
                return s
        return None

    # report string xrefs grouped by function
    report = []
    seen = set()
    for p, lst in by_pat.items():
        for va, s, sec in lst:
            for i in xrefs_for(va):
                fs = func_of(i)
                key = (fs, va)
                if key in seen:
                    continue
                seen.add(key)
                lab = labmap.get(fs, None)
                fname = f"<{lab}>" if lab else f"sub_{fs:x}"
                report.append((fs, fname, va, s, insns[i][0]))
    report.sort()
    lines = []
    for fs, fname, va, s, at in report:
        lines.append(f"{fname} (0x{fs:x}) ref 0x{va:x} {s!r} @0x{at:x}")
    open(os.path.join(OUT, f"{name}-string-xrefs.txt"), "w").write("\n".join(lines) + "\n")
    print(f"string xrefs written: {len(lines)}")

    # ExecReboot call sites: find symbol addr
    exec_reboot = None
    for a, nm in labels:
        if nm == "ExecReboot":
            exec_reboot = a
    print("ExecReboot addr:", hex(exec_reboot) if exec_reboot else None)
    call_lines = []
    if exec_reboot:
        for i, (a, t, l) in enumerate(insns):
            m = re.match(r"bl\s+0x([0-9a-fA-F]+)\s+<ExecReboot>", t)
            if not m:
                continue
            fs = func_of(i)
            lab = labmap.get(fs, None)
            fname = f"<{lab}>" if lab else f"sub_{fs:x}"
            call_lines.append(f"\n=== call ExecReboot @0x{a:x} in {fname} (0x{fs:x})")
            for j in range(max(0, i - 30), i + 1):
                call_lines.append(f"   {insns[j][0]:08x}: {insns[j][1]}")
            # find strings referenced in window before
            win = set()
            adrp = {}
            for j in range(max(0, i - 40), i + 1):
                t2 = insns[j][1]
                m2 = re.match(r"adrp\s+x(\d+), 0x([0-9a-fA-F]+)$", t2)
                if m2:
                    adrp[m2.group(1)] = (int(m2.group(2), 16), j)
                    continue
                m2 = re.match(r"add\s+x(\d+), x(\d+), #0x([0-9a-fA-F]+)$", t2)
                if m2 and m2.group(2) in adrp and j - adrp[m2.group(2)][1] <= 10:
                    val = adrp[m2.group(2)][0] + int(m2.group(3), 16)
                    for va, s, sec in strings:
                        if va == val and sec == ".rodata":
                            win.add(s)
            if win:
                call_lines.append("   referenced strings: " + " | ".join(sorted(win)))
    open(os.path.join(OUT, f"{name}-execreboot-calls.txt"), "w").write("\n".join(call_lines) + "\n")
    print(f"ExecReboot call sites: {call_lines.count('') if call_lines else 0}")
    print("done")

if __name__ == "__main__":
    main()
