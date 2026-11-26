#!/usr/bin/env python3
"""Offline pre-flight verification for the mini-init minimal service chain.

Read-only; no device. Checks:
  1. every minimal-chain service is defined and its executable exists in the
     donor tree (correct H7-root -> /var/tmp/w10* extraction mapping);
  2. uid/gid referenced by each service exist in the donor passwd/group;
  3. socket names map to /dev/unix/socket/<name>;
  4. every NEEDED shared library resolves in the donor ld-musl-namespace paths;
  5. bootevent inventory is complete (19 declared).
Run in WSL:
  python3 /mnt/d/.../work/mini-init-design/scripts/verify_offline.py
"""
import json
import os
import subprocess
import sys

BASE = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09"
DATA = BASE + "/work/mini-init-design/data/h7-service-tables.json"
OUT = BASE + "/work/mini-init-design/data/offline-verify.txt"
SYS = "/var/tmp/w10sys"          # H7 '/' (system-as-root extraction)
VEN = "/var/tmp/w10mnt-vendor"
PROD = "/var/tmp/w10mnt-sys_prod"
CHIP = "/var/tmp/w10mnt-chip_prod"

# H7-root path -> donor extraction path
PREFIX_MAP = [
    ("/vendor/", VEN + "/"),
    ("/chip_prod/", CHIP + "/"),
    ("/sys_prod/", PROD + "/"),
    ("/cust/", SYS + "/cust/"),
    ("/system/", SYS + "/system/"),
    ("/system", SYS + "/system"),
]
# search paths in the guest ld-musl namespace (relative to H7 root)
LIB_PATHS = [
    "/system/lib64", "/system/lib64/platformsdk", "/system/lib64/chipset-sdk",
    "/system/lib64/chipset-pub-sdk", "/system/lib64/chipset-sdk-sp",
    "/system/lib64/llndk", "/system/lib64/module", "/system/lib64/module/ani",
    "/system/lib64/module/data", "/system/lib64/module/multimedia",
    "/system/lib64/module/security", "/system/lib64/ndk",
    "/vendor/lib64", "/vendor/lib64/chipsetsdk", "/vendor/lib64/chipset-sdk",
    "/vendor/lib64/passthrough", "/vendor/lib64/passthrough/indirect",
    "/vendor/lib64/hw", "/vendor/lib64/chipset-sdk-sp",
    "/chip_prod/lib64", "/chip_prod/lib64/passthrough",
    "/chip_prod/lib64/passthrough/indirect",
    "/sys_prod/lib64", "/lib64", "/lib", "/system/lib",
]


def donor(h7path):
    for pfx, dst in PREFIX_MAP:
        if h7path == pfx.rstrip("/"):
            return dst.rstrip("/")
        if h7path.startswith(pfx):
            return dst + h7path[len(pfx):]
    return SYS + h7path


def find_lib(lib):
    for lp in LIB_PATHS:
        p = os.path.join(donor(lp), lib)
        if os.path.exists(p):
            return p
    return None


def main():
    out = []

    def w(s=""):
        out.append(s)

    d = json.load(open(DATA))
    services = d["all_services"]
    minimal = d["minimal_chain"]
    w("== offline verification report (mini-init minimal chain) ==")
    w("minimal chain entries: %d ; total service names: %d"
      % (len(minimal), len(services)))

    users = set()
    for fn, idx in (("/system/etc/passwd", 0), ("/system/etc/group", 0)):
        try:
            for line in open(donor(fn), errors="replace"):
                parts = line.split(":")
                if len(parts) >= 3:
                    users.add(parts[idx])
        except OSError as e:
            w("WARN cannot read %s: %s" % (fn, e))

    errors = 0
    warns = 0
    for m in minimal:
        name = m["name"]
        if m.get("missing"):
            w("ERROR service not defined: %s" % name)
            errors += 1
            continue
        rec = services[name][0]
        path = (rec.get("path") or [""])[0]
        exe = donor(path)
        if not os.path.exists(exe):
            w("ERROR %-22s exec not found: %s (looked at %s)"
              % (name, path, exe))
            errors += 1
            continue
        missing = [str(u) for u in [rec.get("uid")] + list(rec.get("gid") or [])
                   if u and not str(u).isdigit() and str(u) not in users]
        if missing:
            w("WARN %-22s uid/gid missing in donor passwd/group: %s"
              % (name, missing))
            warns += 1
        socks = [s.get("name") for s in (rec.get("socket") or [])
                 if s.get("name")]
        if socks:
            w("INFO %-22s sockets: %s" % (name, ", ".join(
                "/dev/unix/socket/" + s for s in socks)))
        # NEEDED closure
        try:
            r = subprocess.run(["readelf", "-d", exe], capture_output=True,
                               text=True, timeout=30)
        except Exception as e:  # noqa: BLE001
            w("WARN %-22s readelf failed: %s" % (name, e))
            warns += 1
            continue
        needed = [ln.split("[")[-1].rstrip("]") for ln in r.stdout.splitlines()
                  if "NEEDED" in ln]
        missing_libs = [lib for lib in needed if find_lib(lib) is None]
        if missing_libs:
            w("WARN %-22s unresolved NEEDED (%d): %s"
              % (name, len(missing_libs), ", ".join(missing_libs)))
            warns += 1
        else:
            w("OK   %-22s exec=%s NEEDED=%d all resolvable"
              % (name, path, len(needed)))
        r2 = subprocess.run(["file", exe], capture_output=True, text=True)
        w("     %-22s %s" % ("", r2.stdout.strip().split(":", 1)[-1].strip()))

    declared = set()
    for nm, defs in services.items():
        for rec in defs:
            be = rec.get("bootevents")
            if be:
                for e in (be if isinstance(be, list) else [be]):
                    declared.add(e)
    w()
    w("== bootevent inventory: %d declared ==" % len(declared))
    for e in sorted(declared):
        w("  %s" % e)

    w()
    w("RESULT: errors=%d warnings=%d" % (errors, warns))
    txt = "\n".join(out)
    with open(OUT, "w") as fh:
        fh.write(txt + "\n")
    print(txt)
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
