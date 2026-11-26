#!/bin/bash
# v113 = v87 + replace all platformsdk symlinks pointing into chipset-sdk-sp with tmpfs
# copies in the overlay upper (avoids the erofs symlink-read kernel reset), then run render.
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
H=$P/work/boot-image/h7
cp "$H/h7_preinit_v87.c" "$H/h7_preinit_v113.c"
python3 - "$H/h7_preinit_v113.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

anchor = 'static void mlog(const char *tag, i64 val)'
i = s.index(anchor)
j = s.index('\n}\n', i) + 3
block = r'''
static int g_oobe_preopened_fd = -1;

/* v113: replace platformsdk symlinks with real tmpfs copies in the overlay upper.
 * Reading the symlink path through erofs resets the device (ds124); the real file
 * under chipset-sdk-sp reads fine (ds123), so copy from there. */
static void replace_platformsdk_links(void)
{
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/lib64", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/lib64/platformsdk", 0755);
    int df = (int)sys4(SYS_openat, AT_FDCWD, (i64)"/usr/system/lib64/platformsdk",
                       O_RDONLY | 0200000 /*O_DIRECTORY*/, 0);
    if (df < 0) { mlog("plat dir open fail", df); return; }
    static char dbuf[4096];
    i64 copied = 0, attempts = 0;
    for (;;) {
        i64 n = sys3(217 /*getdents64*/, df, (i64)dbuf, 4000);
        if (n <= 0) break;
        i64 off = 0;
        while (off < n) {
            unsigned short reclen = *(unsigned short *)(dbuf + off + 16);
            unsigned char dtype = *(unsigned char *)(dbuf + off + 18);
            const char *nm = dbuf + off + 19;
            if (dtype == 10 /*DT_LNK*/) {
                char src[192], dst[192];
                int k = 0, q = 0;
                const char *sp = "/usr/system/lib64/chipset-sdk-sp/";
                for (int z = 0; sp[z]; z++) src[k++] = sp[z];
                for (int z = 0; nm[z] && k < 180; z++) src[k++] = nm[z];
                src[k] = 0;
                const char *dp = "/mnt/ovl/upper/system/lib64/platformsdk/";
                for (int z = 0; dp[z]; z++) dst[q++] = dp[z];
                for (int z = 0; nm[z] && q < 180; z++) dst[q++] = nm[z];
                dst[q] = 0;
                attempts++;
                i64 r = copy_file(src, dst);
                if (r > 0) copied++;
            }
            off += reclen;
        }
    }
    sys1(SYS_close, df);
    mlog("plat links total", attempts);
    mlog("plat links copied", copied);
}

'''
s = s[:j] + block + s[j:]
marker = '    /* single render_service launcher (auditor syscall probe + kmsg markers) */'
assert marker in s
s = s.replace(marker, '    /* v113: replace platformsdk symlinks with tmpfs copies */\n    replace_platformsdk_links();\n\n' + marker, 1)
p.write_text(s)
print("v113 written")
PY
grep -n 'replace_platformsdk_links\|plat links' "$H/h7_preinit_v113.c" | head

cd "$P"
bash work/harness-v2/tools/build_probe_image.sh --tag ds125 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v113.c 2>&1 | tail -4
