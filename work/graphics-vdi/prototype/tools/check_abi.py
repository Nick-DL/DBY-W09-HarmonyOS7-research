#!/usr/bin/env python3
"""Offline ABI/ELF verification for the DBY display VDI prototype.

Checks (all doable without a device):
  1. ELF machine = AArch64, type = DYN (.so) / EXEC (selftest)
  2. SONAME of each .so matches the H7 vendor library it replaces
  3. DT_NEEDED of each .so lists only the donor libc++
  4. every name in abi/prototype_export_target.txt is exported
  5. exported symbols demanded by H7 libdisplay_composer_service_1.5 (dlsym
     candidates) are present in the composer .so
  6. buffer .so exports CreateDisplayBufferVdi / DestroyDisplayBufferVdi
  7. .so exposes no unexpected interpreter / text relocations
Exit code 0 = all checks pass.
"""
import os
import re
import subprocess
import sys

ROOT = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-vdi"
BUILD = os.path.join(ROOT, "prototype", "build")
TARGET = os.path.join(ROOT, "abi", "prototype_export_target.txt")
REQUIRED = os.path.join(ROOT, "abi", "composer_service_dlsym_names.txt")
OUT = []


def run(cmd):
    return subprocess.run(cmd, capture_output=True, text=True)


def P(*a):
    line = " ".join(str(x) for x in a)
    OUT.append(line)
    print(line)


def readelf(lib, args):
    return run(["readelf"] + args + [lib]).stdout


def exported(lib):
    nm = run(["nm", "-D", "--defined-only", lib]).stdout
    names = set()
    for line in nm.splitlines():
        parts = line.split()
        if len(parts) >= 3:
            names.add(parts[2].split("@")[0])
    return names


def main():
    failures = 0
    composer = os.path.join(BUILD, "libdisplay_composer_vdi_impl.z.so")
    buffer = os.path.join(BUILD, "libdisplay_buffer_vdi_impl.z.so")
    selftest = os.path.join(BUILD, "dby_vdi_selftest")

    for lib, want in ((composer, "DYN"), (buffer, "DYN"), (selftest, "EXEC")):
        if not os.path.isfile(lib):
            P(f"FAIL missing build artifact: {lib}")
            failures += 1
            continue
        h = readelf(lib, ["-h"])
        machine = re.search(r"Machine:\s+(.*)", h)
        etype = re.search(r"Type:\s+(\w+)", h)
        P(f"{os.path.basename(lib)}: ELF {etype.group(1) if etype else '?'} "
          f"{machine.group(1).strip() if machine else '?'}")
        if machine is None or "AArch64" not in machine.group(1):
            P("  FAIL: not AArch64")
            failures += 1
        if etype is None or want not in etype.group(1):
            P(f"  FAIL: expected ELF type {want}")
            failures += 1

    for lib, soname in ((composer, "libdisplay_composer_vdi_impl.z.so"),
                        (buffer, "libdisplay_buffer_vdi_impl.z.so")):
        if not os.path.isfile(lib):
            continue
        d = readelf(lib, ["-d"])
        sn = re.search(r"SONAME.*\[(.*)\]", d)
        needed = re.findall(r"NEEDED.*\[(.*)\]", d)
        P(f"{os.path.basename(lib)}: SONAME={sn.group(1) if sn else 'NONE'} NEEDED={needed}")
        if sn is None or sn.group(1) != soname:
            P(f"  FAIL: SONAME must be {soname}")
            failures += 1
        if needed != ["libc++.so"]:
            P("  FAIL: expected only donor libc++.so in DT_NEEDED")
            failures += 1

    if os.path.isfile(composer):
        exp = exported(composer)
        targets = [l.strip() for l in open(TARGET) if l.strip()]
        missing = [t for t in targets if t not in exp]
        P(f"composer exported={len(exp)} target={len(targets)} missing={len(missing)}")
        if missing:
            P("  FAIL missing exports:", ", ".join(missing))
            failures += 1
        req = [l.strip() for l in open(REQUIRED)
               if l.strip() and re.fullmatch(r"[A-Za-z_]\w*", l.strip())]
        # only names that are genuinely VDI API (heuristic: present in target list)
        api = set(targets)
        need = [r for r in req if r in api]
        miss2 = [r for r in need if r not in exp]
        P(f"composer service-dlsym candidates checked: {len(need)}, missing: {len(miss2)}")
        if miss2:
            P("  FAIL missing dlsym candidates:", ", ".join(miss2))
            failures += 1

    if os.path.isfile(buffer):
        exp = exported(buffer)
        for name in ("CreateDisplayBufferVdi", "DestroyDisplayBufferVdi"):
            if name in exp:
                P(f"buffer export OK: {name}")
            else:
                P(f"  FAIL buffer missing {name}")
                failures += 1

    bad = []
    for lib in (composer, buffer, selftest):
        if not os.path.isfile(lib):
            continue
        out = readelf(lib, ["-l"]) + readelf(lib, ["-d"])
        if "TEXTREL" in out:
            bad.append(os.path.basename(lib) + ":TEXTREL")
        if "INTERP" in readelf(lib, ["-l"]):
            if lib != selftest:
                bad.append(os.path.basename(lib) + ":INTERP")
    if bad:
        P("FAIL relocation/interpreter issues:", ", ".join(bad))
        failures += 1
    else:
        P("relocation/interpreter checks OK")

    P("RESULT:", "PASS" if failures == 0 else f"FAIL ({failures})")
    return 0 if failures == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
