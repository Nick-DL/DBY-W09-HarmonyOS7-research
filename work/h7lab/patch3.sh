#!/bin/bash
# Patch h7lab: skip in-device symlink shadowing (use pre-populated upper instead),
# add 'shadow' + 'mounts' commands.
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()

# 1) replace the in-setup shadow call with a check of the pre-populated upper
old = '''    /* the erofs symlink reset fix: shadow platformsdk symlinks with real files */
    shadow_platformsdk();
'''
new = '''    /* the erofs symlink reset fix: pre-populated overlay upper provides real
     * files for platformsdk symlinks (device never reads those erofs targets) */
    {
        const char *ud = LAB "/ovl/upper/system/lib64/platformsdk";
        int df = (int)SY4(SYS_openat, AT_FDCWD, (i64)ud, O_RDONLY, 0);
        i64 cnt = 0;
        if (df >= 0) {
            static char db[4096];
            for (;;) {
                i64 n = SY3(SYS_getdents64, df, (i64)db, sizeof(db) - 1);
                if (n <= 0) break;
                i64 off = 0;
                while (off < n) {
                    unsigned short rl = *(unsigned short *)(db + off + 16);
                    const char *nm2 = db + off + 19;
                    if (nm2[0] && nm2[0] != '.') cnt++;
                    off += rl;
                }
            }
            SY1(SYS_close, df);
        }
        char lb[80]; char nb[24]; u2s(nb, (u64)cnt);
        scopy(lb, "upper platformsdk files="); scat(lb, nb);
        bootlog(lb);
    }
'''
assert old in s, "shadow call not found"
s = s.replace(old, new, 1)

# 2) add 'mounts' and 'shadow' commands in the dispatcher
old_disp = '''    else if (scmp(cmd, "killall") == 0) {'''
new_disp = '''    else if (scmp(cmd, "shadow") == 0) {
        i64 sup = enter_lab();
        (void)sup;
        rc = (int)shadow_platformsdk();
    }
    else if (scmp(cmd, "mounts") == 0) {
        char p[64]; scopy(p, "/proc/"); { char b[24]; i2s(b, read_sup_pid()); scat(p, b); } scat(p, "/mountinfo");
        int fd = open_rd(p);
        if (fd < 0) { print2("lab is down", 0); rc = 1; }
        else {
            static char buf[65536]; i64 n = SY3(SYS_read, fd, (i64)buf, sizeof(buf) - 1);
            SY1(SYS_close, fd);
            if (n > 0) { buf[n] = 0; write_n(1, buf, n); }
        }
    }
    else if (scmp(cmd, "killall") == 0) {'''
assert old_disp in s, "dispatcher not found"
s = s.replace(old_disp, new_disp, 1)

# 3) mention new commands in usage
s = s.replace('commands: up down status ps exec spawn stop tail svc killall sh\\n',
              'commands: up down status ps exec spawn stop tail svc killall sh mounts shadow\\n')
p.write_text(s)
print('patched3')
PY
bash build.sh 2>&1 | tail -6
