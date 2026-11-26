#!/bin/bash
# Patch h7lab: fake selinuxfs inside the lab so H7 init's getenforce succeeds (permissive),
# which should let it skip/finish its policy-load step instead of exiting.
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()
anchor = '''    /* H7 init exposes parameter workspaces under /dev/__parameters__:'''
new = '''    /* fake selinuxfs: H7 init's load_policy step needs /sys/fs/selinux (getenforce).
     * The lab sysfs has no selinuxfs submount, so provide a minimal tmpfs with
     * permissive values. Android's real selinuxfs is never touched. */
    {
        mkdir_p(LAB_USR "/sys/fs/selinux");
        if (mnt("tmpfs", LAB_USR "/sys/fs/selinux", "tmpfs", 0, "size=4m,mode=0755", "mount fake selinuxfs") == 0) {
            struct { const char *n; const char *v; } sf[] = {
                { "enforce", "0" }, { "mls", "0" }, { "checkreqprot", "0" },
                { "deny_unknown", "0" }, { "reject_unknown", "0" }, { "status", "0" },
                { "policy", "" }, { "commit_pending_bools", "0" }, { "class", "" },
                { "policyvers", "31" }, { "booleans", "" }, { "initialized", "1" }
            };
            for (int i = 0; i < 12; i++) {
                char fp[256];
                path_join(fp, LAB_USR "/sys/fs/selinux/", sf[i].n);
                int fd = open_wr(fp);
                if (fd >= 0) { writes(fd, sf[i].v); SY1(SYS_fsync, fd); SY1(SYS_close, fd); }
            }
            bootlog("fake selinuxfs=permissive");
        }
    }

''' + anchor
assert anchor in s
s = s.replace(anchor, new, 1)
p.write_text(s)
print('patched16')
PY
bash build.sh 2>&1 | tail -4
