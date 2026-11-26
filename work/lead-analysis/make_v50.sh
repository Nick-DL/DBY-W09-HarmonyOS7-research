#!/bin/bash
# v50: fix binderfs mount type ("binder"), verify /dev/binder open, dump pstore of
# the previous (reset) boot into /cache for panic analysis.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v49.c" "$H/h7_preinit_v50.c"
python3 - "$H/h7_preinit_v50.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) binderfs: use kernel fstype "binder"
s = s.replace('i64 mb = sys6(SYS_mount, (i64)"binder", (i64)"/usr/dev/binderfs",\n                      (i64)"binderfs", 0, 0, 0);',
              'i64 mb = sys6(SYS_mount, (i64)"binder", (i64)"/usr/dev/binderfs",\n                      (i64)"binder", 0, 0, 0);')
# 2) after symlinks: verify open /usr/dev/binder
old = '''            mlog("binderfs symlinks", 1);'''
assert old in s
new = '''            mlog("binderfs symlinks", 1);
            {
                int bf = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/usr/dev/binder", O_RDWR, 0, 0, 0);
                mlog("binder open fd", bf);
                status_log("binder_open_fd", bf);
                if (bf >= 0) sys1(SYS_close, bf);
            }'''
s = s.replace(old, new, 1)

# 3) pstore dump helper + call after /sys mount
anchor = '/* append "key=val" to a status file on the cache partition (post-run proof) */'
helper = '''/* copy any regular files from /sys/fs/pstore (previous crash) to cache */
static void dump_pstore(void) {
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/sys/fs/pstore", 0755);
    i64 mr = sys6(SYS_mount, (i64)"pstore", (i64)"/sys/fs/pstore", (i64)"pstore", 0, 0, 0);
    mlog("mount pstore", mr);
    status_log("pstore_mount", mr);
    int df = open_dir("/sys/fs/pstore");
    if (df < 0) { status_log("pstore_dir", df); return; }
    int copied = 0;
    for (;;) {
        char db[2048];
        i64 n = sys3(SYS_getdents64, df, (i64)db, 2048);
        if (n <= 0) break;
        i64 off = 0;
        while (off < n) {
            unsigned short reclen = (unsigned short)(((unsigned char)db[off + 16]) |
                                                     ((unsigned short)((unsigned char)db[off + 17]) << 8));
            if (reclen < 20) break;
            const char *name = db + off + 19;
            if (name[0] != '.' && name[0] != 0) {
                char src[160], dst[160];
                int a = 0;
                const char *pre = "/sys/fs/pstore/";
                while (*pre) src[a++] = *pre++;
                int b = 0;
                while (name[b] && b < 48) { src[a++] = name[b]; b++; }
                src[a] = 0;
                int c = 0;
                const char *pre2 = "/mnt/cache/h7-bringup/pstore-";
                while (*pre2) dst[c++] = *pre2++;
                b = 0;
                while (name[b] && b < 48) { dst[c++] = name[b]; b++; }
                dst[c] = 0;
                int sf = open_rd(src);
                if (sf >= 0) {
                    int tf = open_wr(dst);
                    if (tf >= 0) {
                        i64 total = 0;
                        char buf[4096];
                        for (;;) {
                            i64 r = sys3(SYS_read, sf, (i64)buf, 4096);
                            if (r <= 0) break;
                            sys3(SYS_write, tf, (i64)buf, r);
                            total += r;
                            if (total > 1048576) break;
                        }
                        sys1(SYS_close, tf);
                    }
                    sys1(SYS_close, sf);
                    copied++;
                }
            }
            off += reclen;
        }
    }
    sys1(SYS_close, df);
    status_log("pstore_files", copied);
}

'''
s = s.replace(anchor, helper + anchor, 1)

# call after cache is mounted (so status/target paths exist). Find "mount cache" line block end:
anchor2 = '    logboth("H7DS: direct second-stage launcher start\\n");'
assert anchor2 in s
s = s.replace(anchor2, '    dump_pstore();\n' + anchor2, 1)
p.write_text(s)
print("v50 written")
PY
grep -n 'dump_pstore\|binder_open_fd\|(i64)"binder", 0, 0, 0' "$H/h7_preinit_v50.c" | head
