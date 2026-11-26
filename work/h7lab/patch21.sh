#!/bin/bash
# Patch h7lab: also rewrite boot_detector_enable=1 -> 0 in the fake /proc/cmdline,
# to keep H7 bootfail from declaring failure and triggering its panic path.
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()
old = '''                if (cl[i] == 's' && i + 28 <= n && sncmp(cl + i, "selinux=enforcing", 17) == 0) {
                    const char *rep = "selinux=permissive";
                    for (int z = 0; rep[z] && k < 2100; z++) out[k++] = rep[z];
                    i += 17;
                } else out[k++] = cl[i];'''
new = '''                if (cl[i] == 's' && i + 28 <= n && sncmp(cl + i, "selinux=enforcing", 17) == 0) {
                    const char *rep = "selinux=permissive";
                    for (int z = 0; rep[z] && k < 2100; z++) out[k++] = rep[z];
                    i += 17;
                } else if (cl[i] == 'b' && i + 24 <= n && sncmp(cl + i, "boot_detector_enable=1", 22) == 0) {
                    const char *rep = "boot_detector_enable=0";
                    for (int z = 0; rep[z] && k < 2100; z++) out[k++] = rep[z];
                    i += 21;
                } else out[k++] = cl[i];'''
assert old in s
s = s.replace(old, new, 1)
p.write_text(s)
print('patched21')
PY
bash build.sh 2>&1 | tail -4
