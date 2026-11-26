#!/bin/bash
# v110 = v87 (simple render launcher) + copy host-provided H7 libs into the overlay upper
# before launch, so the loader reads them from tmpfs (not from the donor erofs image).
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
H=$P/work/boot-image/h7
S=/var/tmp/w10sys/system/lib64

mkdir -p "$P/work/donor-libs"
cp "$S/chipset-sdk-sp/libhdi.z.so" "$P/work/donor-libs/libhdi.z.so"
cp "$S/chipset-sdk-sp/libhdi_base.z.so" "$P/work/donor-libs/libhdi_base.z.so"
ls -l "$P/work/donor-libs"

cp "$H/h7_preinit_v87.c" "$H/h7_preinit_v110.c"
python3 - "$H/h7_preinit_v110.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) symbol for oobe_ui.h
anchor = 'static void mlog(const char *tag, i64 val)'
i = s.index(anchor)
j = s.index('\n}\n', i) + 3
s = s[:j] + '\nstatic int g_oobe_preopened_fd = -1;\n' + s[j:]

# 2) copy donor libs into overlay upper before the render launcher
marker = '    /* single render_service launcher (auditor syscall probe + kmsg markers) */'
assert marker in s, "render launcher marker missing"
copy_block = '''    /* v110: shadow the suspicious H7 libs with tmpfs copies (avoid erofs read) */
    {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/lib64", 0755);
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/lib64/chipset-sdk-sp", 0755);
        mlog("shadow hdi", copy_file("/libhdi.z.so",
              "/mnt/ovl/upper/system/lib64/chipset-sdk-sp/libhdi.z.so"));
        mlog("shadow hdi_base", copy_file("/libhdi_base.z.so",
              "/mnt/ovl/upper/system/lib64/chipset-sdk-sp/libhdi_base.z.so"));
    }

''' + marker
s = s.replace(marker, copy_block, 1)
p.write_text(s)
print("v110 written")
PY
grep -n 'shadow hdi' "$H/h7_preinit_v110.c" | head

cd "$P"
bash work/harness-v2/tools/build_probe_image.sh --tag ds122 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v110.c \
  --extra-file "work/donor-libs/libhdi.z.so:/libhdi.z.so" \
  --extra-file "work/donor-libs/libhdi_base.z.so:/libhdi_base.z.so" 2>&1 | tail -4
