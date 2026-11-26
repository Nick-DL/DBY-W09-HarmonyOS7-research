#!/bin/bash
# v95 = v94 + input diagnostics: open /dev/input/eventN (+ /usr/dev/input) and dump
# EVIOCGBIT/EVIOCGNAME/EVIOCGABS results to /cache/h7-bringup/input-diag.txt.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v94.c" "$H/h7_preinit_v95.c"
python3 - "$H/h7_preinit_v95.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

anchor = 'static void imknod_usrdev(void)'
i = s.index(anchor)
# insert helpers before imknod_usrdev
helpers = r'''/* ---- input diagnostics (v95) ---- */
static int dv2s(char *b, i64 v)
{
    char t[24]; int n = 0;
    if (v < 0) { b[0] = '-'; return 1 + dv2s(b + 1, -v); }
    if (v == 0) { b[0] = '0'; return 1; }
    while (v > 0 && n < 23) { t[n++] = (char)('0' + (v % 10)); v /= 10; }
    for (int i = 0; i < n; i++) b[i] = t[n - 1 - i];
    return n;
}
static void dline(const char *s)
{
    int f = (int)sys4(SYS_openat, AT_FDCWD, (i64)"/mnt/cache/h7-bringup/input-diag.txt",
                      0x441 /*WRONLY|CREAT|APPEND*/, 0644);
    if (f < 0) return;
    int n = 0; while (s[n]) n++;
    sys3(SYS_write, f, (i64)s, n);
    sys1(82, f); /* fsync */
    sys1(SYS_close, f);
}
static void dnum(const char *tag, i64 v)
{
    char b[64]; int i = 0;
    while (tag[i]) { b[i] = tag[i]; i++; }
    i += dv2s(b + i, v);
    b[i++] = '\n';
    b[i] = 0;
    dline(b);
}
static void input_diag(void)
{
    const char *dirs[2];
    dirs[0] = "/dev/input/event";
    dirs[1] = "/usr/dev/input/event";
    const char *dnames[2];
    dnames[0] = "D /dev/input/event";
    dnames[1] = "D /usr/dev/input/event";
    /* truncate file first */
    {
        int f = (int)sys4(SYS_openat, AT_FDCWD, (i64)"/mnt/cache/h7-bringup/input-diag.txt",
                          0x241 /*WRONLY|CREAT|TRUNC*/, 0644);
        if (f >= 0) sys1(SYS_close, f);
    }
    for (int di = 0; di < 2; di++) {
        for (int n = 0; n < 4; n++) {
            char path[48]; int i = 0;
            for (const char *q = dirs[di]; *q; q++) path[i++] = *q;
            path[i++] = (char)('0' + n);
            path[i] = 0;
            /* tag + open */
            char tag[64]; int t = 0;
            for (const char *q = dnames[di]; *q; q++) tag[t++] = *q;
            tag[t++] = (char)('0' + n);
            tag[t++] = ' '; tag[t] = 0;
            int fd = (int)sys4(SYS_openat, AT_FDCWD, (i64)path, O_RDONLY | 04000 /*NONBLOCK*/, 0);
            dnum(tag, fd);
            if (fd < 0) continue;
            unsigned char evbits[8]; unsigned char absbits[8];
            for (int k = 0; k < 8; k++) { evbits[k] = 0; absbits[k] = 0; }
            i64 r1 = sys4(SYS_ioctl, fd, 0x80084520 /*EVIOCGBIT(0,8)*/, (i64)evbits, 0);
            i64 r2 = sys4(SYS_ioctl, fd, 0x80084523 /*EVIOCGBIT(EV_ABS,8)*/, (i64)absbits, 0);
            char tag2[64]; int u = 0;
            for (const char *q = dnames[di]; *q; q++) tag2[u++] = *q;
            tag2[u++] = (char)('0' + n); tag2[u++] = ' ';
            const char *s1 = "gbits r=";
            for (int k = 0; s1[k]; k++) tag2[u++] = s1[k];
            tag2[u] = 0;
            dnum(tag2, r1);
            char tag3[64]; int v = 0;
            for (const char *q = dnames[di]; *q; q++) tag3[v++] = *q;
            tag3[v++] = (char)('0' + n); tag3[v++] = ' ';
            const char *s2 = "absbits r=";
            for (int k = 0; s2[k]; k++) tag3[v++] = s2[k];
            tag3[v] = 0;
            dnum(tag3, r2);
            /* evbits[0] and absbits bytes 4..7 (ABS_MT_POSITION_X=0x35 -> byte6 bit5) */
            dnum("  evbyte0=", evbits[0]);
            dnum("  absbyte0=", absbits[0]);
            dnum("  absbyte6=", absbits[6]);
            /* EVIOCGABS(ABS_MT_POSITION_X=0x35) */
            char absinfo[24];
            for (int k = 0; k < 24; k++) absinfo[k] = 0;
            i64 r3 = sys4(SYS_ioctl, fd, 0x80184575 /*EVIOCGABS(0x35)*/, (i64)absinfo, 0);
            dnum("  gabs_mtx_r=", r3);
            /* name */
            char nm[64];
            for (int k = 0; k < 64; k++) nm[k] = 0;
            i64 r4 = sys4(SYS_ioctl, fd, 0x80404506 /*EVIOCGNAME(64)*/, (i64)nm, 0);
            dnum("  gname_r=", r4);
            if (r4 > 0) {
                char nb[80]; int w = 0;
                const char *pre = "  name=";
                for (int k = 0; pre[k]; k++) nb[w++] = pre[k];
                for (int k = 0; k < 63 && nm[k] && w < 78; k++) nb[w++] = nm[k];
                nb[w++] = '\n'; nb[w] = 0;
                dline(nb);
            }
            sys1(SYS_close, fd);
        }
    }
    dline("DIAG-DONE\n");
}

'''
s = s[:i] + helpers + s[i:]

anchor2 = '    imknod_usrdev();'
assert anchor2 in s
s = s.replace(anchor2, anchor2 + '\n    input_diag();', 1)
p.write_text(s)
print("v95 written")
PY
grep -n 'input_diag\|imknod_usrdev' "$H/h7_preinit_v95.c" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds104 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v95.c 2>&1 | tail -4
