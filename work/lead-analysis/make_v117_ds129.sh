#!/bin/bash
# v117 = v116 + SELinux permissive + a service monitor child
# (logs which of samgr/hdf_devmgr/hdf_devhost/render_service are alive every 5s)
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
H=$P/work/boot-image/h7
cp "$H/h7_preinit_v116.c" "$H/h7_preinit_v117.c"
python3 - "$H/h7_preinit_v117.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) SELinux permissive early (after mounts; anchor = mount ulog line if exists else mlog skip)
anchor = '    mlog("skip watchdog nodes", 1);'
assert anchor in s, "anchor missing"
s = s.replace(anchor, '''    /* v117: SELinux permissive to unblock HDI/samgr proxy context checks */
    {
        int sf = (int)sys4(SYS_openat, AT_FDCWD, (i64)"/sys/fs/selinux/enforce", 0x241, 0644);
        if (sf >= 0) { sys3(SYS_write, sf, (i64)"0", 1); sys1(SYS_close, sf); }
        mlog("selinux enforce 0", 0);
    }
''' + anchor, 1)

# 2) monitor child before service chain marker
marker = '    /* v116: root-mode H7 service chain (samgr -> hdf -> composer -> allocator -> render) */'
assert marker in s
monitor = r'''    /* v117: service monitor */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            int lf = open_wr("/mnt/cache/h7-bringup/svc-monitor.log");
            static char dbuf[4096];
            for (;;) {
                struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                ts.tv_sec = 5; ts.tv_nsec = 0;
                sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                int n_samgr = 0, n_hdfm = 0, n_hdfh = 0, n_render = 0;
                int df = (int)sys4(SYS_openat, AT_FDCWD, (i64)"/proc", O_RDONLY, 0);
                if (df >= 0) {
                    for (;;) {
                        i64 n = sys3(SYS_getdents64, df, (i64)dbuf, 4000);
                        if (n <= 0) break;
                        i64 off = 0;
                        while (off < n) {
                            unsigned short reclen = *(unsigned short *)(dbuf + off + 16);
                            const char *nm = dbuf + off + 19;
                            int is_num = 1;
                            for (const char *q = nm; *q; q++) if (*q < '0' || *q > '9') { is_num = 0; break; }
                            if (is_num) {
                                char cp[64]; int ci = 0;
                                const char *pre = "/proc/";
                                while (*pre) cp[ci++] = *pre++;
                                for (const char *q = nm; *q && ci < 50; q++) cp[ci++] = *q;
                                const char *suf = "/comm";
                                while (*suf) cp[ci++] = *suf++;
                                cp[ci] = 0;
                                int cf = (int)sys4(SYS_openat, AT_FDCWD, (i64)cp, O_RDONLY, 0);
                                if (cf >= 0) {
                                    char cb[32]; i64 cn = sys3(SYS_read, cf, (i64)cb, 30);
                                    sys1(SYS_close, cf);
                                    if (cn > 0) {
                                        cb[cn] = 0;
                                        if (cn > 5 && cb[0]=='s'&&cb[1]=='a'&&cb[2]=='m'&&cb[3]=='g'&&cb[4]=='r') n_samgr++;
                                        else if (cn > 9 && cb[0]=='h'&&cb[1]=='d'&&cb[2]=='f'&&cb[3]=='_'&&cb[4]=='d'&&cb[5]=='e'&&cb[6]=='v'&&cb[7]=='m'&&cb[8]=='g') n_hdfm++;
                                        else if (cn > 9 && cb[0]=='h'&&cb[1]=='d'&&cb[2]=='f'&&cb[3]=='_'&&cb[4]=='d'&&cb[5]=='e'&&cb[6]=='v'&&cb[7]=='h'&&cb[8]=='o') n_hdfh++;
                                        else if (cn > 13 && cb[0]=='r'&&cb[1]=='e'&&cb[2]=='n'&&cb[3]=='d'&&cb[4]=='e'&&cb[5]=='r'&&cb[6]=='_'&&cb[7]=='s') n_render++;
                                    }
                                }
                            }
                            off += reclen;
                        }
                    }
                    sys1(SYS_close, df);
                }
                if (lf >= 0) {
                    char lb[128]; int k = 0;
                    const char *tag = "samgr=";
                    for (int z = 0; tag[z]; z++) lb[k++] = tag[z];
                    lb[k++] = (char)('0' + (n_samgr > 9 ? 9 : n_samgr));
                    const char *t2 = " hdfmgr="; for (int z = 0; t2[z]; z++) lb[k++] = t2[z];
                    lb[k++] = (char)('0' + (n_hdfm > 9 ? 9 : n_hdfm));
                    const char *t3 = " hdfhost="; for (int z = 0; t3[z]; z++) lb[k++] = t3[z];
                    lb[k++] = (char)('0' + (n_hdfh > 9 ? 9 : n_hdfh));
                    const char *t4 = " render="; for (int z = 0; t4[z]; z++) lb[k++] = t4[z];
                    lb[k++] = (char)('0' + (n_render > 9 ? 9 : n_render));
                    lb[k++] = '\n';
                    sys3(SYS_write, lf, (i64)lb, k);
                    sys1(82, lf);
                }
            }
            sys1(SYS_exit, 0);
        }
        mlog("svc monitor pid", pid);
    }

''' + marker
s = s.replace(marker, monitor, 1)
p.write_text(s)
print("v117 written")
PY
grep -n 'selinux enforce 0\|svc monitor pid' "$H/h7_preinit_v117.c" | head

cd "$P"
bash work/harness-v2/tools/build_probe_image.sh --tag ds129 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v117.c 2>&1 | tail -4
