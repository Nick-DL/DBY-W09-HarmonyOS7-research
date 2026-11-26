#!/bin/bash
set -eu
BI=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image
cp "$BI/h7/h7_preinit_v21.c" "$BI/h7/h7_preinit_v22.c"
python3 - "$BI/h7/h7_preinit_v22.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) switch helper to the light one
s = s.replace('trace_helper.so', 'trace_lite.so')

# 2) deadman 180 -> 240
s = s.replace('early_deadman(180);', 'early_deadman(240);')
s = s.replace('mlog("deadman-armed", 180);', 'mlog("deadman-armed", 240);')

# 3) fake device nodes after mounting /usr/dev tmpfs
anchor = 'mlog("mount udev", mount_retry("tmpfs", "/usr/dev", "tmpfs", 0, "size=64m,mode=0755", "mount udev"));'
assert anchor in s, "anchor not found"
fake = anchor + '''

    /* create fake nodes for the Kirin devices the donor init waits for; this
     * lets its pre-init `wait` commands succeed instantly instead of 5 s
     * timeouts each. All are char devices pointing at /dev/null (or dirs). */
    {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/block", 0755);
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/block/by-name", 0755);
        const char *fakes[12] = {
            "/usr/dev/block/by-name/oeminfo",
            "/usr/dev/block/by-name/nvme",
            "/usr/dev/block/by-name/secure_storage",
            "/usr/dev/block/by-name/userdata",
            "/usr/dev/block/by-name/bootctrl",
            "/usr/dev/block/by-name/version",
            "/usr/dev/hicrypto",
            "/usr/dev/nve0",
            "/usr/dev/tc_ns_client",
            "/usr/dev/code_sign",
            "/usr/dev/xpm",
            "/usr/dev/encaps"
        };
        for (int fi = 0; fi < 12; fi++) {
            sys3(SYS_unlinkat, AT_FDCWD, (i64)fakes[fi], 0);
            sys4(SYS_mknodat, AT_FDCWD, (i64)fakes[fi], S_IFCHR | 0666, makedev(1, 3));
        }
        mlog("fake dev nodes", 12);
    }'''
s = s.replace(anchor, fake, 1)
p.write_text(s)
print("v22 written")
PY
grep -n 'trace_lite\|fake dev nodes\|deadman-armed' "$BI/h7/h7_preinit_v22.c" | head -10
