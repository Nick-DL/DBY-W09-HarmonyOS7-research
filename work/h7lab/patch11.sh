#!/bin/bash
# Patch h7lab: copy the WHOLE upper-seed tree (not just platformsdk) into the tmpfs overlay
# upper, so the H7 bootfail/load_policy stubs are visible to init.
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()
start = s.index('    /* the erofs symlink reset fix: seed the overlay upper with real files for the')
end = s.index('    /* H7 init exposes parameter workspaces under /dev/__parameters__:')
new = r'''    /* seed the overlay upper with the host-provided tree:
     *  - platformsdk symlink targets as real files (erofs symlink reset fix)
     *  - H7 init bootfail / load_policy stubs (same files the recovery image used) */
    {
        static char stack[8][256];
        int sp = 0;
        scopy(stack[0], LAB "/upper-seed");
        int sd = 0;
        i64 scnt = 0;
        while (sp >= 0) {
            char cur[256];
            scopy(cur, stack[sp--]);
            int df = (int)SY4(SYS_openat, AT_FDCWD, (i64)cur, O_RDONLY, 0);
            if (df < 0) continue;
            static char db[8192];
            for (;;) {
                i64 n = SY3(SYS_getdents64, df, (i64)db, sizeof(db) - 1);
                if (n <= 0) break;
                i64 off = 0;
                while (off < n) {
                    unsigned short rl = *(unsigned short *)(db + off + 16);
                    unsigned char dt = *(unsigned char *)(db + off + 18);
                    const char *nm = db + off + 19;
                    if (nm[0] && nm[0] != '.') {
                        char src[320], dst[320];
                        path_join(src, cur, "/"); scat(src, nm);
                        path_join(dst, LAB "/ovl/upper", src + slen(LAB "/upper-seed"));
                        if (dt == 4 /*DT_DIR*/) {
                            mkdir_p(dst);
                            if (sd < 7) { scopy(stack[++sd], src); }
                        } else if (dt == 8 /*DT_REG*/ || dt == 0) {
                            if (copy_file(src, dst) > 0) scnt++;
                        }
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
s = s[:start] + new + s[end:]
p.write_text(s)
print('patched11')
PY
bash build.sh 2>&1 | tail -5
