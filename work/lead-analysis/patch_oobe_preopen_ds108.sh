#!/bin/bash
# Patch oobe_input_open to consume the pre-opened touch fd directly (skip probing),
# then build ds108 (base v96).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H/oobe_ui.h" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

old = '''static void oobe_input_open(struct oobe_ui *ui, struct oobe_touch_dev *devs)
{
    int ndev = 0;'''
assert old in s, "oobe_input_open anchor not found"
new = '''static void oobe_input_open(struct oobe_ui *ui, struct oobe_touch_dev *devs)
{
    int ndev = 0;
    if (g_oobe_preopened_fd >= 0) {
        devs[0].fd = g_oobe_preopened_fd;
        g_oobe_preopened_fd = -1;
        devs[0].minx = 0; devs[0].maxx = 1599;
        devs[0].miny = 0; devs[0].maxy = 2559;
        devs[0].swap = 0; devs[0].invx = 0; devs[0].invy = 0;
        oobe_zero(devs[0].name, sizeof(devs[0].name));
        {
            const char *nm = "input_mt_wrapper";
            for (int i = 0; i < (int)sizeof(devs[0].name) - 1 && nm[i]; i++)
                devs[0].name[i] = nm[i];
        }
        ui->touch_devs = 1;
        mlog("oobe preopened devs", 1);
        return;
    }'''
s = s.replace(old, new, 1)
p.write_text(s)
print("oobe_input_open patched to use preopened fd")
PY
grep -n 'oobe preopened devs' "$H/oobe_ui.h" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds108 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v96.c 2>&1 | tail -4
