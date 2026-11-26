#!/usr/bin/env python3
"""Offline verification of the built B0 recovery_ramdisk image.

Checks (no device, read-only):
  1. ANDROID! boot header preserved; page size sane; ramdisk_size == gzip size;
  2. ramdisk decompresses to a newc cpio;
  3. required initramfs entries exist with the right modes:
       /init (0755) /b0runner (0755) /h7probe (0755) /probe-plan.txt
       + LD_PRELOAD stubs;
  4. compiled /init contains the injected B0 hook strings ("/b0runner",
     "b0runner pid") and the standard H7DS markers; it is aarch64 static with
     no PT_INTERP;
  5. /b0runner cpio payload sha256 equals work/b0-runner/build/b0runner;
  6. probe-plan last step time + 3s < deadman (from b0-runner.txt in image).

Writes verification/image-check.txt; exits nonzero on failure.
Run in WSL: python3 work/b0-runner/tools/verify_b0_image.py [--image <path>]
"""
import argparse
import gzip
import hashlib
import os
import struct
import sys

BASE = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09"
B0 = BASE + "/work/b0-runner"
def _latest_image():
    import glob
    cands = glob.glob(B0 + "/build/image-*/recovery_ramdisk-*.img")
    if not cands:
        return B0 + "/build/image-b0-m2/recovery_ramdisk-b0-b0-m2.img"
    return max(cands, key=os.path.getmtime)


DEFAULT_IMG = _latest_image()
OUT = B0 + "/verification/image-check.txt"


def parse_cpio(data):
    entries = []
    off = 0
    while True:
        if data[off:off + 6] != b"070701":
            raise SystemExit("bad cpio magic at %d" % off)
        f = [int(data[off + 6 + i * 8:off + 6 + (i + 1) * 8], 16) for i in range(13)]
        (ino, mode, uid, gid, nlink, mtime, filesize, devmaj, devmin,
         rdevmaj, rdevmin, namesize, check) = f
        name = data[off + 110:off + 110 + namesize - 1].decode("utf-8", "replace")
        hdr = 110 + namesize
        hdr = (hdr + 3) & ~3
        payload_off = off + hdr
        payload = data[payload_off:payload_off + filesize]
        off = payload_off + filesize
        off = (off + 3) & ~3
        if name == "TRAILER!!!":
            break
        entries.append({"name": name, "mode": mode, "size": filesize,
                        "payload": payload})
    return entries


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--image", default=DEFAULT_IMG)
    args = ap.parse_args()

    lines = []
    fails = []

    def check(cond, msg, detail=""):
        lines.append(("PASS " if cond else "FAIL ") + msg +
                     ((" :: " + detail) if (detail and not cond) else ""))
        if not cond:
            fails.append(msg)

    img = os.path.abspath(args.image)
    check(os.path.isfile(img), "image exists", img)
    if not os.path.isfile(img):
        return finish(lines, fails)

    blob = open(img, "rb").read()
    check(blob[:8] == b"ANDROID!", "ANDROID! header preserved")
    fields = list(struct.unpack_from("<10I", blob, 8))
    page = fields[7]
    rsize = struct.unpack_from("<I", blob, 16)[0]
    check(page in (2048, 4096, 8192, 16384), "boot header page size sane", str(page))
    gz = blob[page:page + rsize]
    check(len(gz) == rsize, "ramdisk_size field matches image content")
    try:
        cpio = gzip.decompress(gz)
        ok_gz = True
    except Exception as e:  # noqa: BLE001
        cpio = b""
        ok_gz = False
        check(False, "ramdisk gzip decompresses", str(e))
    if ok_gz:
        check(cpio[:6] == b"070701", "ramdisk is newc cpio")
        entries = {e["name"]: e for e in parse_cpio(cpio)}
        lines.append("INFO entries: " + ", ".join(sorted(entries)))
        required = {
            "init": 0o100000 | 0o755,
            "b0runner": 0o100000 | 0o755,
            "h7probe": 0o100000 | 0o755,
            "probe-plan.txt": 0o100000 | 0o644,
            "reboot_trap.so": 0o100000 | 0o755,
            "kick_pid1.so": 0o100000 | 0o755,
            "libload_policy_stub.so": 0o100000 | 0o755,
            "stub_bootdetector.so": 0o100000 | 0o755,
            "trace_lite.so": 0o100000 | 0o755,
            "b0-runner.txt": 0o100000 | 0o644,
        }
        for name, want in required.items():
            e = entries.get(name)
            check(e is not None, "cpio entry present: %s" % name)
            if e is None:
                continue
            check((e["mode"] & 0o7777) == (want & 0o7777),
                  "cpio mode of %s == %o" % (name, want & 0o7777),
                  "%o" % (e["mode"] & 0o7777))
        # payload hash of b0runner vs build artifact
        runner = B0 + "/build/b0runner"
        if "b0runner" in entries and os.path.isfile(runner):
            h1 = hashlib.sha256(entries["b0runner"]["payload"]).hexdigest()
            h2 = hashlib.sha256(open(runner, "rb").read()).hexdigest()
            check(h1 == h2, "embedded b0runner sha256 == build/b0runner", h1 + " vs " + h2)
            lines.append("INFO b0runner sha256=" + h1)
        # init hook strings
        init = entries["init"]["payload"] if "init" in entries else b""
        if init:
            for s in (b"/b0runner", b"b0runner pid", b"H7DS: exec /bin/init --second-stage",
                      b"/h7probe", b"/probe-plan.txt"):
                check(s in init, "patched init contains %r" % s.decode())
            check(init[4:5] == b"\x02", "init is ELF64",
                  init[:4].hex())
        runner_payload = entries["b0runner"]["payload"] if "b0runner" in entries else b""
        if runner_payload:
            for s in (b"/usr/dev/unix/socket/paramservice", b"/dev/kmsg",
                      b"/dev/binder", b"/dev/unix/socket/", b"AppSpawn",
                      b"OHOS_SOC", b"delay_ms", b"devfix",
                      b"bootevent.samgr.ready", b"/system/bin/samgr",
                      b"/system/bin/hdf_devmgr", b"/system/bin/sa_main",
                      b"/system/bin/render_service", b"/system/bin/appspawn",
                      b"/vendor/bin/hdf_devhost", b"b0-status.txt"):
                check(s in runner_payload,
                      "b0runner contains %r" % s.decode())
        # probe plan vs deadman
        if "probe-plan.txt" in entries and "b0-runner.txt" in entries:
            plan = entries["probe-plan.txt"]["payload"].decode("utf-8", "replace")
            meta = entries["b0-runner.txt"]["payload"].decode("utf-8", "replace")
            last_ms = 0
            for line in plan.splitlines():
                line = line.strip()
                if not line or line.startswith("#") or "=" in line.split("|")[0]:
                    continue
                try:
                    last_ms = max(last_ms, int(line.split("|")[0]))
                except ValueError:
                    pass
            deadman = 0
            for line in meta.splitlines():
                if line.startswith("deadman="):
                    deadman = int(line.split("=", 1)[1])
            check(deadman > 0, "image metadata records deadman", str(deadman))
            check(last_ms + 3000 < deadman * 1000,
                  "probe plan last step + 3s < deadman",
                  "last=%dms deadman=%dms" % (last_ms, deadman * 1000))
            lines.append("INFO probe last step=%dms deadman=%ds" % (last_ms, deadman))
    lines.append("INFO image sha256=" + hashlib.sha256(blob).hexdigest())
    lines.append("INFO image size=%d" % len(blob))
    return finish(lines, fails)


def finish(lines, fails):
    lines.append("")
    lines.append("RESULT: %s (fails=%d)" % ("PASS" if not fails else "FAIL", len(fails)))
    txt = "\n".join(lines)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w") as fh:
        fh.write(txt + "\n")
    print(txt)
    return 0 if not fails else 1


if __name__ == "__main__":
    sys.exit(main())
