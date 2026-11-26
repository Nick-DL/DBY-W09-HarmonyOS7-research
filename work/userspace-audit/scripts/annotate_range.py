#!/usr/bin/env python3
"""Annotate an address range of a stripped-but-dynsym ELF: resolve rodata strings and calls."""
import re, subprocess, sys

BASE = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit"
ELF = BASE + "/elf"
OUT = BASE + "/evidence/init-re"

def sections(elf):
    out = subprocess.run(["readelf", "-SW", elf], capture_output=True, text=True).stdout
    secs = []
    for line in out.splitlines():
        m = re.match(r"\s*\[\s*\d+\]\s+(\S+)\s+(\S+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)", line)
        if m and m.group(2) != "NOBITS":
            secs.append((m.group(1), int(m.group(3), 16), int(m.group(4), 16), int(m.group(5), 16)))
    return secs

def strmap(elf):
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
                for name, addr, off, size in secs:
                    if off <= i < off + size and name in (".rodata", ".data.rel.ro", ".data"):
                        res[addr + (i - off)] = (data[i:j].decode("ascii", "replace"), name)
                        break
            i = j
        else:
            i += 1
    return res

def syms(elf):
    out = subprocess.run(["readelf", "-sW", elf], capture_output=True, text=True).stdout
    m = {}
    for line in out.splitlines():
        f = re.match(r"\s*\d+:\s+([0-9a-f]+)\s+(\d+)\s+FUNC\s+\S+\s+\S+\s+\S+\s+(\S+)", line)
        if f:
            m[int(f.group(1), 16)] = f.group(3).split("@")[0]
    return m

def main():
    elfname = sys.argv[1]
    start = int(sys.argv[2], 16)
    stop = int(sys.argv[3], 16)
    tag = sys.argv[4] if len(sys.argv) > 4 else f"{start:x}-{stop:x}"
    elf = f"{ELF}/system/bin/{elfname}" if elfname in ("init",) else f"{ELF}/ramdisk/bin/{elfname}"
    dis = subprocess.run(["llvm-objdump", "-d", "--no-show-raw-insn",
                          f"--start-address={start}", f"--stop-address={stop}", elf],
                         capture_output=True, text=True).stdout
    sm = strmap(elf)
    sym = syms(elf)
    lines = []
    adrp = {}
    for line in dis.splitlines():
        m = re.match(r"\s*([0-9a-f]+):\s+(.*)$", line)
        if not m:
            continue
        a, t = int(m.group(1), 16), m.group(2).strip()
        ann = ""
        m2 = re.match(r"adrp\s+x(\d+), 0x([0-9a-f]+)$", t)
        if m2:
            adrp[m2.group(1)] = int(m2.group(2), 16)
        m2 = re.match(r"add\s+x(\d+), x(\d+), #0x([0-9a-f]+)$", t)
        if m2 and m2.group(2) in adrp:
            va = adrp[m2.group(2)] + int(m2.group(3), 16)
            if va in sm:
                ann += f"   ; STR {sm[va][0]!r}"
        m2 = re.match(r"bl\s+0x([0-9a-f]+)", t)
        if m2:
            tgt = int(m2.group(1), 16)
            nm = sym.get(tgt)
            ann += f"   ; CALL {nm if nm else hex(tgt)}"
        lines.append(f"{a:08x}: {t}{ann}")
    open(f"{OUT}/{elfname}-{tag}.ann.txt", "w").write("\n".join(lines) + "\n")
    print(f"[{elfname} {tag}] {len(lines)} insns -> {OUT}/{elfname}-{tag}.ann.txt")
    for l in lines:
        if "; STR" in l or "; CALL" in l or " cbnz " in l or " cbz " in l or " ret" in l:
            print(l)

if __name__ == "__main__":
    main()
