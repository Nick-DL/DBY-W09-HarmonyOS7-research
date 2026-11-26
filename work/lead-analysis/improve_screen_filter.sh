#!/bin/bash
# ds39: cleaner on-screen log (always apply exclusion; more filtered lines).
set -eu
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/fb_screen.h
python3 - "$F" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) split exclusion out of fb_kw so raw fallback also drops spam
old = '''static int fb_kw(const char *s) {
    const char *inc[14] = {"[pid=", "Init]", "ERROR", "[H7MLOG]", "H7DS", "kickdog",
                           "bootfail", "Service", "service", "wait for file",
                           "Exec cmd", "SELINUX", "sub init", "Access file"};
    const char *exc[16] = {"kworker/", "FG_", "power_vote", "PMIC", "fg_", "batt",
                           "charger", "usb_", "WB:", "ALG:", "cap_learning", "SMB",
                           "cpufreq", "msm_thermal", "cpuidle", "devfreq"};
    for (int k = 0; k < 16; k++) {
        const char *kw = exc[k];
        for (const char *q = s; *q; q++) {
            const char *a = q; const char *b = kw;
            while (*a && *b && *a == *b) { a++; b++; }
            if (!*b) return 0;
        }
    }
    for (int k = 0; k < 14; k++) {
        const char *kw = inc[k];
        for (const char *q = s; *q; q++) {
            const char *a = q; const char *b = kw;
            while (*a && *b && *a == *b) { a++; b++; }
            if (!*b) return 1;
        }
    }
    return 0;
}'''
new = '''static int fb_is_spam(const char *s) {
    const char *exc[20] = {"kworker/", "FG_", "power_vote", "PMIC", "fg_", "batt",
                           "charger", "usb_", "WB:", "ALG:", "cap_learning", "SMB",
                           "cpufreq", "msm_thermal", "cpuidle", "devfreq", "cur_now",
                           "fg_delta", "FG_DELTA", "hwlog"};
    for (int k = 0; k < 20; k++) {
        const char *kw = exc[k];
        for (const char *q = s; *q; q++) {
            const char *a = q; const char *b = kw;
            while (*a && *b && *a == *b) { a++; b++; }
            if (!*b) return 1;
        }
    }
    return 0;
}
static int fb_kw(const char *s) {
    const char *inc[14] = {"[pid=", "Init]", "ERROR", "[H7MLOG]", "H7DS", "kickdog",
                           "bootfail", "Service", "service", "wait for file",
                           "Exec cmd", "SELINUX", "sub init", "Access file"};
    if (fb_is_spam(s)) return 0;
    for (int k = 0; k < 14; k++) {
        const char *kw = inc[k];
        for (const char *q = s; *q; q++) {
            const char *a = q; const char *b = kw;
            while (*a && *b && *a == *b) { a++; b++; }
            if (!*b) return 1;
        }
    }
    return 0;
}'''
assert old in s
s = s.replace(old, new, 1)

# 2) raw fallback: skip spam lines too
s = s.replace('            if (!filter || fb_kw(l)) {',
              '            if ((!filter && !fb_is_spam(l)) || fb_kw(l)) {')

# 3) more lines
s = s.replace('#define FB_MAXLINES 46', '#define FB_MAXLINES 60')
p.write_text(s)
print("screen filter improved")
PY
grep -n 'fb_is_spam\|FB_MAXLINES' "$F" | head
