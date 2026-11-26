#!/usr/bin/env python3
"""Generate src/service_table.h for the B0 side-car service runner (M2, multi-service).

Source of truth (offline, read-only):
  * work/mini-init-design/data/h7-service-tables.json   (service specs from donor cfg)
  * /var/tmp/w10sys/system/etc/passwd|group            (numeric uid/gid resolution)
  * the donor cfg files referenced by the JSON         (job `mkdir` lines -> pre_mkdirs)

M2 service order (dependency rationale in README):
  ueventd(optional) -> samgr -> hdf_devmgr -> composer_host -> allocator_host
  -> render_service -> foundation -> appspawn

Each entry carries: path/argv, uid, gid list, Linux capabilities, environment,
pre-created directories (from the donor cfg jobs), optional pre-created UNIX
socket (name/mode/uid/gid, passed to the child via OHOS_SOCKET_<name>),
bootevent name and enable flags.

Run (WSL):
  python3 /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/b0-runner/scripts/gen_service_table.py
Options:
  --out <path>   output header (default ../src/service_table.h)
  --check        do not write; exit 1 if the on-disk header differs
"""
import argparse
import hashlib
import json
import os
import sys

BASE = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09"
MINI_JSON = BASE + "/work/mini-init-design/data/h7-service-tables.json"
DONOR_SYS = "/var/tmp/w10sys"
OUT_DEFAULT = BASE + "/work/b0-runner/src/service_table.h"

# ordered table; run_by_default=0 services are only started with --all
SERVICES = [
    # name              flags (keep in sync with scripts/check_service_table.py)
    {"name": "ueventd", "run_by_default": 0, "optional": 1,
     "comment": "optional: needs AF_NETLINK socket env; enable with --all"},
    {"name": "samgr", "run_by_default": 1, "optional": 0,
     "comment": "M1 milestone: binder IPC / SA manager"},
    {"name": "hdf_devmgr", "run_by_default": 1, "optional": 1,
     "comment": "HDF device manager (Kirin driver set may fail on DBY)"},
    {"name": "composer_host", "run_by_default": 1, "optional": 1,
     "comment": "chip_prod hdf_devhost; Kirin display VDI (graphics workstream)"},
    {"name": "allocator_host", "run_by_default": 1, "optional": 1,
     "comment": "chip_prod hdf_devhost; buffer allocator"},
    {"name": "render_service", "run_by_default": 1, "optional": 1,
     "comment": "graphic_2d render service (needs composer/GPU)"},
    {"name": "foundation", "run_by_default": 1, "optional": 1,
     "comment": "sa_main /system/profile/foundation.json (BMS/AMS/WMS host)"},
    {"name": "appspawn", "run_by_default": 1, "optional": 1,
     "comment": "app spawner; socket AppSpawn pre-created by the runner"},
]

COMMON_ENV = [
    "PATH=/system/bin:/bin:/vendor/bin",
    "LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64",
    "HOME=/",
]

# Linux capability numbers (include/uapi/linux/capability.h)
CAPS = {
    "CHOWN": 0, "DAC_OVERRIDE": 1, "DAC_READ_SEARCH": 2, "FOWNER": 3,
    "FSETID": 4, "KILL": 5, "SETGID": 6, "SETUID": 7, "SETPCAP": 8,
    "LINUX_IMMUTABLE": 9, "NET_BIND_SERVICE": 10, "NET_BROADCAST": 11,
    "NET_ADMIN": 12, "NET_RAW": 13, "IPC_LOCK": 14, "IPC_OWNER": 15,
    "SYS_MODULE": 16, "SYS_RAWIO": 17, "SYS_CHROOT": 18, "SYS_PTRACE": 19,
    "SYS_PACCT": 20, "SYS_ADMIN": 21, "SYS_BOOT": 22, "SYS_NICE": 23,
    "SYS_RESOURCE": 24, "SYS_TIME": 25, "SYS_TTY_CONFIG": 26, "MKNOD": 27,
    "LEASE": 28, "AUDIT_WRITE": 29, "AUDIT_CONTROL": 30, "SETFCAP": 31,
    "MAC_OVERRIDE": 32, "MAC_ADMIN": 33, "SYSLOG": 34, "WAKE_ALARM": 35,
    "BLOCK_SUSPEND": 36, "AUDIT_READ": 37,
}


def load_tables():
    users, groups = {}, {}
    for fn, table in (("/system/etc/passwd", users), ("/system/etc/group", groups)):
        path = DONOR_SYS + fn
        try:
            with open(path, "r", errors="replace") as fh:
                for line in fh:
                    parts = line.strip().split(":")
                    if len(parts) >= 3 and parts[2].isdigit():
                        table[parts[0]] = int(parts[2])
        except OSError as e:
            raise SystemExit("cannot read donor %s: %s" % (path, e))
    return users, groups


def resolve(name, table, kind, default=None):
    if name is None:
        return default
    if isinstance(name, int):
        return name
    if str(name).isdigit():
        return int(str(name))
    if name in table:
        return table[name]
    if default is not None:
        return default
    raise SystemExit("cannot resolve %s %r in donor passwd/group" % (kind, name))


def load_minimal():
    try:
        with open(MINI_JSON, "r") as fh:
            data = json.load(fh)
    except OSError as e:
        raise SystemExit("missing mini-init-design table %s: %s" % (MINI_JSON, e))
    by_name = {}
    for rec in data.get("minimal_chain", []):
        if rec.get("missing"):
            continue
        by_name[rec["name"]] = rec
    for name, defs in (data.get("all_services") or {}).items():
        if name not in by_name and defs:
            by_name[name] = defs[0]
    return by_name


def parse_mode(tok):
    try:
        return int(tok, 8) & 0o7777
    except (TypeError, ValueError):
        return 0o755


def extract_pre_mkdirs(cfg_path, users, groups):
    """Collect `mkdir <path> [mode] [uid] [gid]` commands from the service cfg
    jobs (the donor init would run these as jobs; the runner just pre-creates
    the directories). /dev/* paths are skipped (handled by the dev fixup)."""
    if not cfg_path or not os.path.isfile(cfg_path):
        return []
    try:
        with open(cfg_path, "r", errors="replace") as fh:
            d = json.load(fh)
    except Exception:  # noqa: BLE001
        return []
    seen = set()
    out = []
    for job in d.get("jobs", []) or []:
        for cmd in job.get("cmds", []) or []:
            toks = cmd.split()
            if len(toks) < 2 or toks[0] != "mkdir":
                continue
            path = toks[1]
            if path.startswith("/dev") or path in seen:
                continue
            mode = parse_mode(toks[2]) if len(toks) > 2 else 0o755
            uid = resolve(toks[3], users, "uid", 0) if len(toks) > 3 else 0
            gid = resolve(toks[4], groups, "gid", 0) if len(toks) > 4 else 0
            seen.add(path)
            out.append((path, mode, uid, gid))
            if len(out) >= 48:
                return out
    return out


def service_socket(rec, users, groups):
    socks = rec.get("socket") or []
    if not socks:
        return None
    # the runner only pre-creates AF_UNIX sockets; AF_NETLINK (ueventd) needs
    # protocol-specific setup that the skeleton does not implement yet.
    s = None
    for cand in socks:
        fam = str(cand.get("family", ""))
        if fam in ("AF_UNIX", "AF_LOCAL"):
            s = cand
            break
    if s is None:
        return None
    name = s.get("name")
    if not name:
        return None
    perm = s.get("permissions", "0660")
    try:
        perm = int(perm, 8) & 0o7777
    except (TypeError, ValueError):
        perm = 0o660
    uid = resolve(s.get("uid", rec.get("uid")), users, "uid", 0)
    gid = resolve(s.get("gid", (rec.get("gid") or [0])[0]), groups, "gid", 0)
    return {"name": name, "perm": perm, "uid": uid, "gid": gid}


def caps_of(rec):
    out = []
    for c in rec.get("caps") or []:
        name = str(c).upper()
        if name.startswith("CAP_"):
            name = name[4:]
        if name in CAPS:
            out.append(CAPS[name])
        else:
            raise SystemExit("unknown capability %r" % c)
    return out


def str_array(name, items):
    lines = ["static const char *const %s[] = {" % name]
    for it in items:
        lines.append('    "%s",' % str(it).replace("\\", "\\\\").replace('"', '\\"'))
    lines.append("    0,")
    lines.append("};")
    return lines


def int_array(name, items):
    lines = ["static const int %s[] = {" % name]
    for it in items:
        lines.append("    %d," % it)
    lines.append("};")
    return lines


def build_header():
    users, groups = load_tables()
    specs = load_minimal()
    out = []
    out.append("/* AUTO-GENERATED by scripts/gen_service_table.py -- do not edit. */")
    out.append("/* source: work/mini-init-design/data/h7-service-tables.json")
    out.append(" * numeric uid/gid: /var/tmp/w10sys/system/etc/{passwd,group}")
    out.append(" * pre_mkdirs parsed from the donor cfg job `mkdir` commands */")
    out.append("#ifndef B0_SERVICE_TABLE_H")
    out.append("#define B0_SERVICE_TABLE_H")
    out.append("")
    out.append("typedef struct b0_svc {")
    out.append("    const char *name;")
    out.append("    const char *path;")
    out.append("    const char *const *argv;")
    out.append("    int uid;")
    out.append("    int gid_count;")
    out.append("    const int *gids;")
    out.append("    const char *const *env;")
    out.append("    int cap_count;")
    out.append("    const int *caps;")
    out.append("    int pre_mkdir_count;")
    out.append("    const char *const *pre_mkdirs;")
    out.append("    const char *socket_name;")
    out.append("    int socket_perm;")
    out.append("    int socket_uid;")
    out.append("    int socket_gid;")
    out.append("    const char *bootevent;")
    out.append("    int optional;")
    out.append("    int run_by_default;")
    out.append("} b0_svc_t;")
    out.append("")
    out.extend(str_array("b0_common_env", COMMON_ENV))
    out.append("")

    entries = []
    for spec in SERVICES:
        name = spec["name"]
        rec = specs.get(name)
        if not rec:
            raise SystemExit("service %r not found in mini-init-design table" % name)
        path = (rec.get("path") or [""])[0]
        argv = rec.get("path") or [path]
        uid = resolve(rec.get("uid", "root"), users, "uid")
        gid_names = rec.get("gid") or []
        if isinstance(gid_names, str):
            gid_names = [gid_names]
        gids = [resolve(g, groups, "gid") for g in gid_names] or [uid]
        caps = caps_of(rec)
        pre = extract_pre_mkdirs(rec.get("cfg") or "", users, groups)
        sock = service_socket(rec, users, groups)
        be = rec.get("bootevents")
        if isinstance(be, list):
            be = be[0] if be else ""
        be = be or ""

        c_argv = "b0_%s_argv" % name
        c_gids = "b0_%s_gids" % name
        c_caps = "b0_%s_caps" % name
        c_pre = "b0_%s_pre" % name
        out.extend(str_array(c_argv, argv))
        out.extend(int_array(c_gids, gids))
        out.extend(int_array(c_caps, caps) if caps else ["static const int %s[1] = {0};" % c_caps])
        if pre:
            out.extend(str_array(c_pre, ["%s|%d|%d|%d" % p for p in pre]))
        else:
            out.append("static const char *const %s[1] = {0};" % c_pre)
        out.append("")
        out.append("static const b0_svc_t b0_%s = {" % name)
        out.append('    "%s",' % name)
        out.append('    "%s",' % path)
        out.append("    %s," % c_argv)
        out.append("    %d," % uid)
        out.append("    %d," % len(gids))
        out.append("    %s," % c_gids)
        out.append("    b0_common_env,")
        out.append("    %d," % len(caps))
        out.append("    %s," % c_caps)
        out.append("    %d," % len(pre))
        out.append("    %s," % (c_pre if pre else "0"))
        out.append("    %s," % ('"%s"' % sock["name"] if sock else "0"))
        out.append("    %d," % (sock["perm"] if sock else 0))
        out.append("    %d," % (sock["uid"] if sock else 0))
        out.append("    %d," % (sock["gid"] if sock else 0))
        out.append('    "%s",' % be)
        out.append("    %d," % spec["optional"])
        out.append("    %d," % spec["run_by_default"])
        out.append("};")
        out.append("")
        entries.append("    &b0_%s," % name)
        print("  %-14s path=%-44s uid=%-6d gids=%-24s caps=%s pre=%d sock=%s"
              % (name, path, uid, gids, caps, len(pre), sock["name"] if sock else "-"))

    out.append("static const b0_svc_t *const b0_services[] = {")
    out.extend(entries)
    out.append("};")
    out.append("static const int b0_service_count = %d;" % len(SERVICES))
    out.append("")
    out.append("/* launch order: %s */" % " -> ".join(s["name"] for s in SERVICES))
    out.append("#endif /* B0_SERVICE_TABLE_H */")
    out.append("")
    return "\n".join(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=OUT_DEFAULT)
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    text = build_header()
    data = text.encode("utf-8")
    sha = hashlib.sha256(data).hexdigest()
    if args.check:
        try:
            cur = open(args.out, "rb").read()
        except OSError as e:
            print("FAIL missing %s: %s" % (args.out, e))
            return 1
        if cur != data:
            print("FAIL %s is out of date vs generator" % args.out)
            print("     on-disk sha256=%s generated sha256=%s"
                  % (hashlib.sha256(cur).hexdigest()[:16], sha[:16]))
            return 1
        print("PASS %s matches generator (sha256 %s)" % (args.out, sha[:16]))
        return 0
    with open(args.out, "wb") as fh:
        fh.write(data)
    print("wrote %s (%d bytes, sha256 %s)" % (args.out, len(data), sha))
    return 0


if __name__ == "__main__":
    sys.exit(main())
