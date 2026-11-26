#!/bin/bash
# Patch h7lab: deterministic overlay-upper seeding from a MANIFEST file
# (replaces the flaky recursive directory walk and the separate stub list).
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()
start = s.index('    /* seed the overlay upper with the host-provided tree:')
end = s.index('    /* H7 init exposes parameter workspaces under /dev/__parameters__:')
new = r'''    /* deterministic overlay-upper seeding: /data/h7-lab/upper-seed/MANIFEST lists
     * every file (relative path). This replaces the recursive walk, which was
     * unreliable on this f2fs/toybox combination. */
    {
        const char *seed = LAB "/upper-seed";
        const char *upper = LAB "/ovl/upper";
        char mpath[256]; path_join(mpath, seed, "/MANIFEST");
        i64 mcnt = 0;
        int mf = open_rd(mpath);
        if (mf >= 0) {
            static char mb[65536];
            i64 mn = SY3(SYS_read, mf, (i64)mb, sizeof(mb) - 1);
            SY1(SYS_close, mf);
            if (mn > 0) {
                mb[mn] = 0;
                i64 i = 0;
                while (i < mn) {
                    /* one relative path per line */
                    i64 j = i;
                    while (j < mn && mb[j] != '\n') j++;
                    if (j > i) {
                        char rel[320]; i64 rl = j - i;
                        if (rl > 300) rl = 300;
                        for (i64 z = 0; z < rl; z++) rel[z] = mb[i + z];
                        rel[rl] = 0;
                        char src[420], dst[420];
                        path_join(src, seed, "/"); scat(src, rel);
                        path_join(dst, upper, "/"); scat(dst, rel);
                        /* create parent dirs of dst */
                        char dir[420];
                        scopy(dir, dst);
                        i64 dl = slen(dir);
                        for (i64 z = dl - 1; z > 0; z--) if (dir[z] == '/') { dir[z] = 0; break; }
                        mkdir_p(dir);
                        if (copy_file(src, dst) > 0) mcnt++;
                    }
                    i = j + 1;
                }
            }
        }
        char lb[96]; char nb[24]; u2s(nb, (u64)mcnt);
        scopy(lb, "seeded files (manifest)="); scat(lb, nb); bootlog(lb);
    }

'''
s = s[:start] + new + s[end:]
p.write_text(s)
print('patched20')
PY
bash build.sh 2>&1 | tail -4
