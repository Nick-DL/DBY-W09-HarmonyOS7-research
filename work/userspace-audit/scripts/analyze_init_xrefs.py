#!/usr/bin/env python3
"""Static xref/context helper for stripped-but-dynsym-annotated OHOS init binaries.

- parses llvm-objdump -d --no-show-raw-insn output (labels from dynsym)
- maps .rodata strings to vaddr and finds ADRP+ADD xrefs in .text
- prints containing function label, xref site and N preceding instructions
"""
import re, subprocess, sys, os, json

DIS_DIR = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/work-disasm"
ELF_DIR = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf"
OUT_DIR = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/init-re"

def sections(elf):
    out = subprocess.run(["readelf", "-SW", elf], capture_output=True, text=True).stdout
    secs = []
    for line in out.splitlines():
        m = re.match(r"\s*\[\s*\d+\]\s+(\S+)\s+(\S+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)", line)
        if m and m.group(2) != "NOBITS":
            name, typ, addr, off, size = m.groups()
            secs.append((name, int(addr, 16), int(off, 16), int(size, 16)))
    return secs

def vaddr_of_fileoff(secs, off):
    for name, addr, soff, size in secs:
        if soff <= off < soff + size:
            return addr + (off - soff), name
    return None, None

def fileoff_of_vaddr(secs, vaddr):
    for name, addr, soff, size in secs:
        if addr <= vaddr < addr + size:
            return soff + (vaddr - addr), name
    return None, None

def all_strings(elf, minlen=4):
    """return list of (fileoff, string)"""
    data = open(elf, "rb").read()
    res = []
    i = 0
    n = len(data)
    while i < n:
        if 32 <= data[i] < 127:
            j = i
            while j < n and 32 <= data[j] < 127:
                j += 1
            if j - i >= minlen:
                res.append((i, data[i:j].decode("ascii", "replace")))
            i = j
        else:
            i += 1
    return res

def parse_dis(path):
    insns = []      # (addr, text, label)
    labels = []     # (addr, name)
    cur = None
    for line in open(path, encoding="utf-8", errors="replace"):
        m = re.match(r"^([0-9a-f]{8,16}) <([^>]+)>:\s*$", line)
        if m:
            cur = m.group(2)
            labels.append((int(m.group(1), 16), cur))
            continue
        m = re.match(r"\s*([0-9a-fA-F]+):\s+(.*)$", line)
        if m:
            insns.append((int(m.group(1), 16), m.group(2).strip(), cur))
    return insns, labels

def find_xrefs(insns, target):
    """ADRP + ADD pairs (also MOV from adrp page with add shifted)"""
    hits = []
    adrp = {}  # reg -> page address
    for i, (a, t, lab) in enumerate(insns):
        m = re.match(r"adrp\s+x(\d+), 0x([0-9a-fA-F]+)$", t)
        if m:
            reg, page = m.group(1), int(m.group(2), 16)
            adrp[reg] = (page, i)
            continue
        m = re.match(r"add\s+x(\d+), x(\d+), #0x([0-9a-fA-F]+)$", t)
        if m:
            rd, rn, imm = m.group(1), m.group(2), int(m.group(3), 16)
            if rn in adrp:
                page, idx = adrp[rn]
                if i - idx <= 8:
                    val = page + imm
                    if val == target:
                        hits.append((a, i, lab))
        # ldr wX, [xY, #imm]? skip
    return hits

def label_for(labels, addr):
    best = None
    for a, name in labels:
        if a <= addr:
            best = (a, name)
        else:
            break
    return best

def main():
    targets = [
        "Start init second stage.",
        "InitParamService pipe: %s.",
        "[startup_failed]Init param service failed %d",
        "/dev/__parameters__/",
        "Add node %s to space %s failed! memory is not enough, system reboot!",
        "[startup_failed]Load Security Lable failed! system reboot! %d",
        "[startup_failed]default_param memory is not enough, system reboot! %d",
        "[startup_failed] LoadRequiredFstab failed %d",
        "[startup_failed]Mount required partitions failed; please check fstab file %d",
        "Cannot load fstab from command line, try read from fstab.required",
        "fstab not found from cmdline, try to get it from file",
        "/vendor/etc/fstab.%s",
        "loadSelinuxPolicy",
        "preLoadSelinuxPolicy",
        "/sys/fs/selinux",
        "[%s:%d]Start init second stage.",
        "/dev/kmsg",
        "/dev/bbox",
        "ExecReboot",
        "[%s:%d]ExecReboot %s",
        "Install selinuxadp.",
        "Failed to get fstab.required",
        "fstab file is %s",
        "read fstab item",
        "selinux",
        "restorecon",
    ]
    for name, elf, dis in [
        ("init", os.path.join(ELF_DIR, "system/bin/init"), os.path.join(DIS_DIR, "init.dis.txt")),
        ("init_early", os.path.join(ELF_DIR, "ramdisk/bin/init_early"), os.path.join(DIS_DIR, "init_early.dis.txt")),
    ]:
        secs = sections(elf)
        strs = all_strings(elf, 4)
        sv = {}
        for off, s in strs:
            va, sec = vaddr_of_fileoff(secs, off)
            if va is not None:
                sv.setdefault(s, []).append((va, sec))
        insns, labels = parse_dis(dis)
        print(f"\n############ {name}: {len(insns)} insns, {len(labels)} labels ############")
        for t in targets:
            if t not in sv:
                continue
            for va, sec in sv[t]:
                if sec not in (".rodata", ".rodata.str1.1", ".data.rel.ro", ".data"):
                    pass
                hits = find_xrefs(insns, va)
                if not hits:
                    continue
                print(f"\n=== [{name}] string {t!r} @0x{va:x} ({sec}) xrefs={len(hits)}")
                for a, i, lab in hits[:4]:
                    labinfo = label_for(labels, a)
                    print(f"  xref @0x{a:x} in label <{labinfo[1]}>+0x{a-labinfo[0]:x}" if labinfo else f"  xref @0x{a:x}")
                    start = max(0, i - 12)
                    for j in range(start, i + 1):
                        print(f"      {insns[j][0]:08x}: {insns[j][1]}")

if __name__ == "__main__":
    main()
