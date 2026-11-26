#!/usr/bin/env python3
"""Dump context around bl <syscall>/<ioctl> call sites and try to decode const args."""
import subprocess, re, sys, os

ELF = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf"

def dis(path):
    return subprocess.run(["llvm-objdump", "-d", "--no-show-raw-insn", path],
                          capture_output=True, text=True, errors="replace").stdout.splitlines()

def parse(lines):
    out = []
    for line in lines:
        m = re.match(r"\s*([0-9a-fA-F]+):\s+(.*)$", line)
        if m:
            out.append((int(m.group(1), 16), m.group(2).strip()))
    return out

def imm(s):
    m = re.search(r"#(-?0x[0-9a-fA-F]+|-?\d+)", s)
    if not m:
        return None
    v = m.group(1)
    return int(v, 16) if v.lower().lstrip("-").startswith("0x") else int(v, 0)

def const_to(insns, idx, reg, back=10):
    """Try to reconstruct constant written to reg before insns[idx] (movz/movk pairs, ldr literal)."""
    regs = {reg}
    if reg in ("x1", "w1"):
        regs = {"x1", "w1"}
    if reg in ("x0", "w0"):
        regs = {"x0", "w0"}
    lo = None
    hi = None
    for j in range(idx - 1, max(-1, idx - back) - 1, -1):
        a, t = insns[j]
        for r in regs:
            if re.match(r"(?:mov|movz)\s+%s,\s*#(0x[0-9a-fA-F]+|\d+)" % r, t):
                v = imm(t)
                if hi is None or True:
                    if hi is not None and lo is not None:
                        pass
                    if lo is None:
                        lo = v
                    break
            if re.match(r"movk\s+%s,\s*#(0x[0-9a-fA-F]+|\d+),\s*lsl\s*#16" % r, t):
                hi = imm(t)
                break
            if re.match(r"movn\s+%s," % r, t):
                pass
    if lo is not None:
        val = lo & 0xFFFF
        if hi is not None:
            val |= (hi & 0xFFFF) << 16
        return val
    return None

def ioc_decode(req):
    if isinstance(req, int):
        dir = (req >> 30) & 3
        size = (req >> 16) & 0x3FFF
        typ = (req >> 8) & 0xFF
        nr = req & 0xFF
        dirs = {0: "none", 1: "write", 2: "read", 3: "rw"}
        return f"dir={dirs[dir]} type=0x{typ:02x}({chr(typ) if 32 <= typ < 127 else '?'}) nr={nr} size={size}"
    return "?"

def report(rel):
    path = os.path.join(ELF, rel)
    if not os.path.exists(path):
        print(f"### {rel}: MISSING"); return
    insns = parse(dis(path))
    print(f"\n### {rel} insns={len(insns)}")
    for i, (a, t) in enumerate(insns):
        mcall = re.match(r"bl\s+.*<(syscall|ioctl|ioctl@plt|syscall@plt)>", t)
        if not mcall:
            continue
        kind = mcall.group(1).split("@")[0]
        c0 = const_to(insns, i, "x0")
        c1 = const_to(insns, i, "x1")
        print(f"\n  [{kind}] @0x{a:x} x0const={c0 if c0 is None else hex(c0)} x1const={c1 if c1 is None else hex(c1)}")
        if kind == "ioctl" and c1 is not None:
            print(f"      ioctl decode: {ioc_decode(c1)}")
        start = max(0, i - 10)
        for j in range(start, i + 1):
            mark = ">>" if j == i else "  "
            print(f"      {mark} {insns[j][0]:08x}: {insns[j][1]}")

def main():
    for rel in sys.argv[1:]:
        report(rel)

if __name__ == "__main__":
    main()
