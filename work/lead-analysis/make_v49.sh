#!/bin/bash
# v49: fix status_log (fd was clobbered by dup3 to stdout) + move cap drop before chroot
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v48.c" "$H/h7_preinit_v49.c"
python3 - "$H/h7_preinit_v49.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) status_log: reopen-append each call (robust against fd juggling)
start = s.index('/* append "key=val" to a status file on the cache partition (post-run proof) */')
end = s.index('static void dump_file_to_log(const char *path, const char *tag) {')
new_fn = '''/* append "key=val" to a status file on the cache partition (post-run proof) */
static void status_log(const char *key, i64 val) {
    int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/mnt/cache/h7-bringup/preinit-status.txt",
                       0x441 /*O_WRONLY|O_CREAT|O_APPEND*/, 0644, 0, 0, 0);
    if (fd < 0) {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/cache/h7-bringup", 0755);
        fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/mnt/cache/h7-bringup/preinit-status.txt",
                       0x441, 0644, 0, 0, 0);
        if (fd < 0) return;
    }
    char b[128];
    int n = 0;
    while (key[n] && n < 80) { b[n] = key[n]; n++; }
    b[n++] = '=';
    char t[24]; int k = 0;
    i64 v = val < 0 ? -val : val;
    if (val < 0) b[n++] = '-';
    if (v == 0) t[k++] = '0';
    while (v > 0) { t[k++] = (char)('0' + (v % 10)); v /= 10; }
    while (k > 0) b[n++] = t[--k];
    b[n++] = '\\n';
    sys3(SYS_write, fd, (i64)b, n);
    sys1(SYS_fsync, fd);
    sys1(SYS_close, fd);
}

'''
s = s[:start] + new_fn + s[end:]

# 2) move cap drop before chroot
cap_block = '''
        /* static binaries (H7 init) ignore LD_PRELOAD; make any reboot()
         * syscall it issues fail by dropping CAP_SYS_BOOT from the bounding
         * set before exec (). */
        {
            i64 cr = sys6(SYS_prctl_k, PR_CAPBSET_DROP_k, CAP_SYS_BOOT_k, 0, 0, 0, 0);
            mlog("cap sys_boot drop", cr);
            status_log("cap_sys_boot_drop", cr);
        }'''
assert cap_block in s
s = s.replace(cap_block, '\n', 1)
anchor = '    /* chroot and exec the H7 second-stage init as PID1 */\n    {'
assert anchor in s
s = s.replace(anchor, '''    /* static binaries (H7 init) ignore LD_PRELOAD; make any reboot() syscall
     * it issues fail by dropping CAP_SYS_BOOT from the bounding set before
     * exec(). */
    {
        i64 cr = sys6(SYS_prctl_k, PR_CAPBSET_DROP_k, CAP_SYS_BOOT_k, 0, 0, 0, 0);
        mlog("cap sys_boot drop", cr);
        status_log("cap_sys_boot_drop", cr);
    }
''' + anchor, 1)

# 3) extra status markers around overrides to verify status_log works
s = s.replace('    status_log("cfg_overrides", 1);',
              '    status_log("cfg_overrides", 1);\n    status_log("status_alive", 2);', 1)
p.write_text(s)
print("v49 written")
PY
grep -n 'status_alive\|cap_sys_boot_drop\|0x441' "$H/h7_preinit_v49.c" | head
