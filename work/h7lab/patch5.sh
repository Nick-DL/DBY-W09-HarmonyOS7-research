#!/bin/bash
# Patch h7lab:
#  - overlay upper/work on tmpfs (recovery-proven layout; avoids the f2fs/overlay
#    ovl_copyattr kernel oops we just hit in dmesg)
#  - seed platformsdk regular files from /data/h7-lab/upper-seed into the tmpfs upper
#  - stronger supervisor liveness check (comm == h7lab)
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()

# 1) mount tmpfs on /data/h7-lab/ovl before using upper/work
old = '''    mkdir_p(LAB);
    mkdir_p(LAB_LOGS);
    mkdir_p(LAB_RUN);
    mkdir_p(LAB "/ovl/upper");
    mkdir_p(LAB "/ovl/work");
    mkdir_p(LAB "/sysro");'''
new = '''    mkdir_p(LAB);
    mkdir_p(LAB_LOGS);
    mkdir_p(LAB_RUN);
    mkdir_p(LAB "/ovl");
    mkdir_p(LAB "/sysro");'''
assert old in s
s = s.replace(old, new, 1)

# after unshare/private, mount tmpfs on ovl and create upper/work
old2 = '''    r = SY6(SYS_mount, (i64)"none", (i64)"/", (i64)0, MS_REC | MS_PRIVATE, 0, 0);
    if (r != 0) { bootlog("make / private failed"); }
'''
new2 = '''    r = SY6(SYS_mount, (i64)"none", (i64)"/", (i64)0, MS_REC | MS_PRIVATE, 0, 0);
    if (r != 0) { bootlog("make / private failed"); }
    /* overlay upper/work on tmpfs (same layout that worked in recovery; avoids
     * overlayfs copy-up bugs on f2fs that reset the device) */
    if (mnt("tmpfs", LAB "/ovl", "tmpfs", 0, "size=512m,mode=0755", "mount ovl tmpfs") != 0) {
        status_write("failed: ovl tmpfs"); return -1;
    }
    mkdir_p(LAB "/ovl/upper");
    mkdir_p(LAB "/ovl/work");
'''
assert old2 in s
s = s.replace(old2, new2, 1)

# 2) seed platformsdk files into the tmpfs upper (from /data/h7-lab/upper-seed)
old3 = '''    /* the erofs symlink reset fix: pre-populated overlay upper provides real
     * files for platformsdk symlinks (device never reads those erofs targets) */
'''
new3 = '''    /* the erofs symlink reset fix: seed the overlay upper with real files for the
     * platformsdk symlinks (device never reads those erofs targets) */
    {
        const char *seed = LAB "/upper-seed/system/lib64/platformsdk";
        const char *dst = LAB "/ovl/upper/system/lib64/platformsdk";
        mkdir_p(LAB "/ovl/upper/system");
        mkdir_p(LAB "/ovl/upper/system/lib64");
        mkdir_p(LAB "/ovl/upper/system/lib64/platformsdk");
        int df = (int)SY4(SYS_openat, AT_FDCWD, (i64)seed, O_RDONLY, 0);
        i64 scnt = 0;
        if (df >= 0) {
            static char db[8192];
            for (;;) {
                i64 n = SY3(SYS_getdents64, df, (i64)db, sizeof(db) - 1);
                if (n <= 0) break;
                i64 off = 0;
                while (off < n) {
                    unsigned short rl = *(unsigned short *)(db + off + 16);
                    const char *nm2 = db + off + 19;
                    if (nm2[0] && nm2[0] != '.') {
                        char sp[320], dp[320];
                        path_join(sp, seed, "/"); scat(sp, nm2);
                        path_join(dp, dst, "/"); scat(dp, nm2);
                        if (copy_file(sp, dp) > 0) scnt++;
                    }
                    off += rl;
                }
            }
            SY1(SYS_close, df);
        }
        char lb[80]; char nb[24]; u2s(nb, (u64)scnt);
        scopy(lb, "seeded upper files="); scat(lb, nb);
        bootlog(lb);
    }
'''
assert old3 in s
s = s.replace(old3, new3, 1)

# 3) stronger supervisor liveness: /proc/<pid>/comm must be h7lab
old4 = '''    char p[64]; scopy(p, "/proc/"); { char b[24]; u2s(b, (u64)pid); scat(p, b); } scat(p, "/comm");
    return open_rd(p) >= 0;'''
new4 = '''    char p[64]; scopy(p, "/proc/"); { char b[24]; u2s(b, (u64)pid); scat(p, b); } scat(p, "/comm");
    int fd = open_rd(p);
    if (fd < 0) return 0;
    char cb[16]; i64 cn = SY3(SYS_read, fd, (i64)cb, 12);
    SY1(SYS_close, fd);
    if (cn <= 0) return 0;
    for (i64 i = 0; i < cn; i++) if (cb[i] == '\\n') cb[i] = 0;
    return sncmp(cb, "h7lab", 5) == 0;'''
assert old4 in s
s = s.replace(old4, new4, 1)
p.write_text(s)
print('patched5')
PY
bash build.sh 2>&1 | tail -5
