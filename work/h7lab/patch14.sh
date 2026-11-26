#!/bin/bash
# Patch h7lab: fix stub seeding (mkdir_p on parent dirs, not on file paths) + add 'size' cmd.
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()

old = '''            i64 extra = 0;
            for (int i = 0; i < 5; i++) {
                char sp[320], dp[320];
                path_join(sp, LAB "/upper-seed", rel[i]);
                path_join(dp, LAB "/ovl/upper", rel[i]);
                mkdir_p(dp);
                if (copy_file(sp, dp) > 0) extra++;
            }'''
new = '''            mkdir_p(LAB "/ovl/upper/system/lib64");
            mkdir_p(LAB "/ovl/upper/system/lib64/init");
            i64 extra = 0;
            for (int i = 0; i < 5; i++) {
                char sp[320], dp[320];
                path_join(sp, LAB "/upper-seed", rel[i]);
                path_join(dp, LAB "/ovl/upper", rel[i]);
                if (copy_file(sp, dp) > 0) extra++;
            }'''
assert old in s
s = s.replace(old, new, 1)

# add 'size' command helper + dispatcher
helper = r'''
static int cmd_size(char *const *argv)
{
    if (!argv[0]) { print2("usage: h7lab size <path>", 0); return 1; }
    if (enter_lab() < 0) return 1;
    static char st[128];
    i64 r = SY4(79 /*fstatat*/, AT_FDCWD, (i64)argv[0], (i64)st, 0);
    if (r != 0) { print2("size: stat failed", 0); return 1; }
    i64 sz = 0;
    for (int i = 0; i < 8; i++) ((char *)&sz)[i] = st[48 + i]; /* aarch64 struct stat: st_size@48 */
    char b[96]; scopy(b, "size="); { char nb[24]; i2s(nb, sz); scat(b, nb); scat(b, "  "); }
    scat(b, argv[0]);
    print2(b, 0);
    return 0;
}
'''
anchor = 'static int cmd_init(void)'
s = s.replace(anchor, helper + '\n' + anchor, 1)
old2 = '    else if (scmp(cmd, "init") == 0) rc = cmd_init();'
new2 = '    else if (scmp(cmd, "init") == 0) rc = cmd_init();\n    else if (scmp(cmd, "size") == 0) rc = cmd_size(&g_argv[2]);'
assert old2 in s
s = s.replace(old2, new2, 1)
s = s.replace('commands: up down status ps exec spawn stop tail svc killall sh mounts shadow trace init\\n',
              'commands: up down status ps exec spawn stop tail svc killall sh mounts shadow trace init size\\n')
p.write_text(s)
print('patched14')
PY
bash build.sh 2>&1 | tail -4
