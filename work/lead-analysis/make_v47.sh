#!/bin/bash
# v47: disable Huawei PMIC charger shutdown watchdog via sysfs + status file.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v46.c" "$H/h7_preinit_v47.c"
python3 - "$H/h7_preinit_v47.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# ---- status_log helper: insert before dump_file_to_log ----
anchor = 'static void dump_file_to_log(const char *path, const char *tag) {'
helper = '''/* append "key=val" to a status file on the cache partition (post-run proof) */
static int g_stfd = -2;
static void status_log(const char *key, i64 val) {
    if (g_stfd == -2) {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/cache/h7-bringup", 0755);
        g_stfd = open_wr("/mnt/cache/h7-bringup/preinit-status.txt");
        if (g_stfd < 0) g_stfd = -1;
    }
    if (g_stfd < 0) return;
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
    sys3(SYS_write, g_stfd, (i64)b, n);
    sys1(SYS_fsync, g_stfd);
}

'''
s = s.replace(anchor, helper + anchor, 1)

# ---- charger watchdog disable: after cache mount ----
anchor2 = '''    mlog("mount cache", mount_retry("/dev/sda10", "/mnt/cache", "ext4", 0, 0, "mount cache"));'''
assert anchor2 in s
block = anchor2 + '''
    /* v47: the Huawei PMIC charger watchdog is armed without a feeder in this
     * environment (barks, then hard-resets ~15 s after H7 userspace starts).
     * The charger sysfs "shutdown_watchdog" attribute (WATCHDOG_DISABLE) is
     * consumed by the Huawei charging framework to disable it. */
    {
        const char *wd = "/sys/devices/platform/qcom,huawei_charger/shutdown_watchdog";
        i64 wr = write_sys_file(wd, "1\\n");
        char rb[32];
        i64 rn = read_path(wd, rb, 31);
        status_log("wdt_disable_write", wr);
        status_log("wdt_disable_read", rn > 0 ? (i64)(rb[0] - '0') : -1);
    }'''
s = s.replace(anchor2, block, 1)

# ---- status markers for cfg overrides / binderfs ----
s = s.replace('    neutralise_cfg("watchdog.cfg");',
              '    neutralise_cfg("watchdog.cfg");\n    status_log("cfg_overrides", 1);', 1)
s = s.replace('        mlog("mount binderfs", mb);',
              '        mlog("mount binderfs", mb);\n        status_log("binderfs_mount", mb);', 1)
p.write_text(s)
print("v47 written")
PY
grep -n 'status_log\|wdt_disable' "$H/h7_preinit_v47.c" | head
