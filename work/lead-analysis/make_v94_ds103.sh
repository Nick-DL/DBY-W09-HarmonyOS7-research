#!/bin/bash
# v94 = v93 + create /usr/dev/input/eventN (chroot tmpfs dev) so OOBE can see touch devices.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v93.c" "$H/h7_preinit_v94.c"
python3 - "$H/h7_preinit_v94.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# top-level helper after input_bringup include
anchor = '#include "input_bringup_section.h"'
assert anchor in s
helper = anchor + r'''

/* task-26b: also create /usr/dev/input/eventN (chroot /dev is a separate tmpfs) */
static void imknod_usrdev(void)
{
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/input", 0755);
    for (int n = 0; n < 10; n++) {
        char sp[40];
        int i = 0;
        const char *pre = "/sys/class/input/event";
        for (int k = 0; pre[k]; k++) sp[i++] = pre[k];
        sp[i++] = (char)('0' + n);
        const char *suf = "/dev";
        for (int k = 0; suf[k]; k++) sp[i++] = suf[k];
        sp[i] = 0;
        int f = (int)sys4(SYS_openat, AT_FDCWD, (i64)sp, O_RDONLY, 0);
        if (f < 0) continue;
        char buf[32];
        i64 r = sys3(SYS_read, f, (i64)buf, 31);
        sys1(SYS_close, f);
        if (r <= 0) continue;
        buf[r] = 0;
        int maj = 0, min = 0, k = 0, seen = 0;
        while (k < r && buf[k] >= '0' && buf[k] <= '9') { maj = maj * 10 + (buf[k] - '0'); k++; }
        if (k < r && buf[k] == ':') { k++; seen = 1; } else continue;
        while (k < r && buf[k] >= '0' && buf[k] <= '9') { min = min * 10 + (buf[k] - '0'); k++; }
        if (!seen) continue;
        char tp[40];
        int j = 0;
        const char *tpre = "/usr/dev/input/event";
        for (int q = 0; tpre[q]; q++) tp[j++] = tpre[q];
        tp[j++] = (char)('0' + n);
        tp[j] = 0;
        i64 mr = sys4(SYS_mknodat, AT_FDCWD, (i64)tp, S_IFCHR | 0666, makedev(maj, min));
        mlog("usrdev input node", mr);
    }
}
'''
s = s.replace(anchor, helper, 1)

# call it after input_bringup_init()
anchor2 = '    input_bringup_init();'
assert anchor2 in s
s = s.replace(anchor2, anchor2 + '\n    imknod_usrdev();', 1)
p.write_text(s)
print("v94 written")
PY
grep -n 'imknod_usrdev' "$H/h7_preinit_v94.c" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds103 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v94.c 2>&1 | tail -4
