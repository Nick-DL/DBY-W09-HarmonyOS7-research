#!/usr/bin/env python3
"""Scan donor HarmonyOS 7 ELF set for syscall usage.

Method:
 1. llvm-objdump -d --no-show-raw-insn
 2. For every instruction `svc #0`, look back within the current function for the
    nearest `mov w8/x8, #imm` (or movz/movn) -> syscall number.  x8 set from a
    register/load is counted as "dynamic" (musl syscall() trampoline).
 3. For `bl <syscall>` call sites, look back for `mov w0/x0, #imm` -> SYS_xxx arg.
 4. For `bl <ioctl>` call sites, reconstruct w1/x1 request code (movz+movk).
 5. Also dump `/dev/...` strings found in the binary.
Outputs JSON per file + aggregate summary to stdout.
"""
import json, os, re, subprocess, sys, struct

KERNEL_USED_HDR = "/var/tmp/matepad11-kernel4-reference/include/uapi/asm-generic/unistd.h"
OUTDIR = "/var/tmp/h7-abi-audit/syscall"

# Post-4.19 arm64 (asm-generic) syscall names, for classification of numbers
# not present in the DBY 4.19.157 header.  Reference: Linux 6.x asm-generic/unistd.h
POST_419 = {
 424:"pidfd_send_signal",425:"io_uring_setup",426:"io_uring_enter",427:"io_uring_register",
 428:"open_tree",429:"move_mount",430:"fsopen",431:"fsconfig",432:"fsmount",433:"fspick",
 434:"pidfd_open",435:"clone3",436:"close_range",437:"openat2",438:"pidfd_getfd",
 439:"faccessat2",440:"process_madvise",441:"epoll_pwait2",442:"mount_setattr",
 443:"quotactl_fd",444:"landlock_create_ruleset",445:"landlock_add_rule",446:"landlock_restrict_self",
 447:"memfd_secret",448:"process_mrelease",449:"futex_waitv",450:"set_mempolicy_home_node",
 451:"cachestat",452:"fchmodat2",453:"map_shadow_stack",454:"futex_wake",455:"futex_wait",
 456:"futex_requeue",457:"statmount",458:"listmount",459:"lsm_get_self_attr",
 460:"lsm_set_self_attr",461:"lsm_list_modules",462:"mseal",
}

def kernel_syscalls():
    names = {}
    maxnr = None
    if not os.path.exists(KERNEL_USED_HDR):
        return names, maxnr
    txt = open(KERNEL_USED_HDR, encoding="utf-8", errors="replace").read()
    for m in re.finditer(r"#define __NR_([A-Za-z0-9_]+)\s+(\d+)", txt):
        names.setdefault(int(m.group(2)), m.group(1))
    m = re.search(r"#define __NR_syscalls\s+(\d+)", txt)
    if m:
        maxnr = int(m.group(1))
    return names, maxnr

def func_symbols(path):
    """parse dynsym (+symtab when present) function ranges"""
    syms = []
    for args in (["readelf", "-sW", path],):
        try:
            out = subprocess.run(args, capture_output=True, text=True, errors="replace").stdout
        except Exception:
            continue
        for line in out.splitlines():
            m = re.match(r"\s*\d+:\s+([0-9a-fA-F]+)\s+(\d+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(.+)$", line)
            if not m:
                continue
            val, size, typ, bind, vis, ndx, name = m.groups()
            if typ != "FUNC" or ndx == "UND":
                continue
            if name.startswith("$") or size == "0":
                continue
            syms.append((int(val, 16), int(size), name))
    syms.sort()
    return syms

def find_func(syms, addr):
    lo, hi = 0, len(syms)
    # binary search last sym with val <= addr
    while lo < hi:
        mid = (lo + hi) // 2
        if syms[mid][0] <= addr:
            lo = mid + 1
        else:
            hi = mid
    best = None
    for idx in range(max(0, lo - 3), lo):
        v, s, n = syms[idx]
        if v <= addr < v + s:
            best = (n, addr - v)
    if best:
        return best
    if lo > 0:
        v, s, n = syms[lo - 1]
        if addr - v < 0x8000:
            return (n, addr - v)
        return (n, addr - v)
    return ("?", 0)

IMM_RE = re.compile(r"#(-?0x[0-9a-fA-F]+|\d+)")

def parse_imm(s):
    m = IMM_RE.search(s)
    if not m:
        return None
    try:
        return int(m.group(1), 16) if m.group(1).lower().startswith(("0x", "-0x")) else int(m.group(1), 0)
    except ValueError:
        return None

def scan_elf(path):
    out = subprocess.run(["llvm-objdump", "-d", "--no-show-raw-insn", path],
                         capture_output=True, text=True, errors="replace")
    lines = out.stdout.splitlines()
    syms = func_symbols(path)
    insns = []  # (addr, text)
    for line in lines:
        m = re.match(r"\s*([0-9a-fA-F]+):\s+(.*)$", line)
        if not m:
            continue
        insns.append((int(m.group(1), 16), m.group(2).strip()))

    used = {}          # syscall number -> list of (func, addr)
    dynamic_svc = []   # (func, addr)
    syscall_calls = {} # nr -> list of (func, addr)
    ioctl_reqs = {}    # request -> list of (func, addr)
    unknown_svc = 0

    def collect(addr, text, pattern, target):
        for j in range(len(insns) - 1, -1, -1):
            a, t = insns[j]
            if a > addr:
                continue
            if a < addr - 64 * 4:   # 64 instruction window
                break
            m = re.search(pattern, t)
            if m:
                v = parse_imm(m.group(0))
                if v is not None:
                    target(addr, v)
                return True
        return False

    def backtrack_imm(addr, regs, maxlook=40):
        """Return imm written to any of regs shortly before addr (latest write wins)."""
        seen = {}
        for j in range(len(insns) - 1, -1, -1):
            a, t = insns[j]
            if a >= addr:
                continue
            if (addr - a) // 4 > maxlook:
                break
            # stop at branch-with-link that is not the target instruction's predecessor
            for reg in regs:
                if reg in seen:
                    continue
                m = re.match(r"(?:mov|movz)\s+(?:x|w)%d,\s*(#-?(?:0x[0-9a-fA-F]+|\d+))(?:\s*//.*)?$" % reg, t)
                if m:
                    seen[reg] = parse_imm(t)
                    continue
                m = re.match(r"movn\s+(?:x|w)%d,\s*#(?:0x[0-9a-fA-F]+|\d+)(?:\s*//.*)?$" % reg, t)
                if m:
                    v = parse_imm(t)
                    if v is not None:
                        seen[reg] = (~v) & 0xFFFFFFFF
                    continue
            if len(seen) == len(regs):
                break
        return seen

    for idx, (addr, text) in enumerate(insns):
        if re.match(r"svc\s+#0$", text) or text == "svc\t#0":
            fn, off = find_func(syms, addr)
            # nearest mov to x8 within same function-ish window
            n = None
            dynamic = False
            for j in range(idx - 1, max(-1, idx - 48), -1):
                a, t = insns[j]
                if addr - a > 48 * 4:
                    break
                m = re.match(r"(?:mov|movz)\s+(?:x|w)8,\s*(#-?(?:0x[0-9a-fA-F]+|\d+))(?:\s*//.*)?$", t)
                if m:
                    n = parse_imm(t)
                    break
                if re.match(r"(?:mov|add|ldr|adrp)\s+(?:x|w)8,", t) or re.match(r"(?:ldr)\s+w8,", t):
                    dynamic = True
                    break
            if n is not None:
                used.setdefault(n, []).append([fn, off])
            elif dynamic:
                dynamic_svc.append([fn, off])
            else:
                unknown_svc += 1
        elif re.match(r"bl\s+.*<syscall>$", text):
            fn, off = find_func(syms, addr)
            s = backtrack_imm(addr, [0], maxlook=24)
            if 0 in s and s[0] is not None:
                syscall_calls.setdefault(s[0], []).append([fn, off])
        elif re.match(r"bl\s+.*<ioctl>$", text):
            fn, off = find_func(syms, addr)
            s = backtrack_imm(addr, [1], maxlook=24)
            # try movz+movk pair
            req = None
            for j in range(idx - 1, max(-1, idx - 30), -1):
                a, t = insns[j]
                if addr - a > 30 * 4:
                    break
                m = re.match(r"(?:mov|movz)\s+(?:x|w)1,\s*#(0x[0-9a-fA-F]+|\d+)(?:\s*//.*)?$", t)
                if m:
                    req = parse_imm(t)
                    # look for movk w1, #imm, lsl #16 just before
                    for k in range(j - 1, max(-1, j - 3), -1):
                        t2 = insns[k][1]
                        m2 = re.match(r"movk\s+(?:x|w)1,\s*#(0x[0-9a-fA-F]+|\d+),\s*lsl\s*#16(?:\s*//.*)?$", t2)
                        if m2:
                            req = (req & 0xFFFF) | ((parse_imm(t2) & 0xFFFF) << 16)
                            break
                    break
            if req is not None:
                ioctl_reqs.setdefault(req, []).append([fn, off])

    # strings: /dev paths
    devstrings = set()
    sout = subprocess.run(["strings", "-n", "4", path], capture_output=True, text=True, errors="replace").stdout
    for s in sout.splitlines():
        for m in re.finditer(r"/dev/[A-Za-z0-9._/*-]+", s):
            devstrings.add(m.group(0))
        for m in re.finditer(r"/sys/[A-Za-z0-9._/:-]+", s):
            devstrings.add(m.group(0))
        for m in re.finditer(r"/proc/[A-Za-z0-9._/:-]+", s):
            devstrings.add(m.group(0))
    return {
        "file": path,
        "size": os.path.getsize(path),
        "syscalls": {str(k): {"count": len(v), "examples": v[:6]} for k, v in sorted(used.items())},
        "dynamic_svc": {"count": len(dynamic_svc), "examples": dynamic_svc[:6]},
        "unknown_svc": unknown_svc,
        "syscall_fn_call_sites": {str(k): {"count": len(v), "examples": v[:6]} for k, v in sorted(syscall_calls.items())},
        "ioctl_requests": {hex(k): {"count": len(v), "examples": v[:6]} for k, v in sorted(ioctl_reqs.items())},
        "dev_paths": sorted(devstrings),
    }

def main():
    files = sys.argv[1:]
    os.makedirs(OUTDIR, exist_ok=True)
    names, maxnr = kernel_syscalls()
    aggregate = {}
    results = []
    for f in files:
        try:
            r = scan_elf(f)
        except Exception as e:
            print(f"ERROR {f}: {e}", file=sys.stderr)
            continue
        results.append(r)
        rel = os.path.relpath(f, "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf")
        json.dump(r, open(os.path.join(OUTDIR, rel.replace("/", "__") + ".json"), "w"), indent=1)
        for nr in r["syscalls"]:
            aggregate.setdefault(int(nr), set()).add(rel)
        for nr in r["syscall_fn_call_sites"]:
            aggregate.setdefault(int(nr), set()).add(rel)
    print(f"kernel max syscall nr (__NR_syscalls-1) = {maxnr-1 if maxnr else '?'}")
    print(f"files scanned = {len(results)}")
    print("\n=== aggregate syscall numbers used (svc immediate + syscall() const) ===")
    print(f"{'nr':>5}  {'4.19?':5}  {'name':32}  files")
    for nr in sorted(aggregate):
        ok = "YES" if (maxnr and nr < maxnr) else "NO"
        name = names.get(nr) or POST_419.get(nr, "?")
        print(f"{nr:>5}  {ok:5}  {name:32}  {','.join(sorted(aggregate[nr]))}")
    missing = [nr for nr in sorted(aggregate) if maxnr and nr >= maxnr]
    print("\n=== USED BUT ABSENT IN DBY 4.19.157 ===")
    for nr in missing:
        print(f"  {nr} {POST_419.get(nr, '?')} in {','.join(sorted(aggregate[nr]))}")
    json.dump({"max_supported": (maxnr - 1) if maxnr else None,
               "aggregate": {str(k): sorted(v) for k, v in aggregate.items()},
               "names": {str(k): (names.get(k) or POST_419.get(k, "?")) for k in aggregate}},
              open(os.path.join(OUTDIR, "aggregate.json"), "w"), indent=1)

if __name__ == "__main__":
    main()
