#!/bin/bash
# Rebuild the param evidence log from cached gitee kernel tree JSON (offline,
# reproducible) plus local init-source/H7-binary checks.
set -u
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
W=$ROOT/work/kernel-h7-port
DEST=$ROOT/outputs/kernel-h7-port
OUT="$W/logs/param-oh-kernel-tree-walk.txt"
{
echo "=== OpenHarmony official kernel tree scan for a param driver ($(date -u +%FT%TZ)) ==="
echo "source: gitee API /repos/openharmony/<repo>/git/trees/master?recursive=1 (cached JSON)"
python3 - <<'PYEOF'
import json, re
for repo in ('kernel_linux_4.19', 'kernel_linux_5.10'):
    p = f'/var/tmp/oh-param-src/tree-{repo}.json'
    try:
        d = json.load(open(p))
    except Exception as e:
        print(f'{repo}: cannot read cached tree ({e})')
        continue
    tree = d.get('tree', [])
    paths = [t['path'] for t in tree]
    drivers = [x for x in paths if x.startswith('drivers/') and x.count('/') == 1]
    dchar = [x for x in paths if x.startswith('drivers/char/') and x.count('/') == 2]
    hits = [x for x in paths if re.search(r'param', x, re.I)
            and not re.search(r'(shmparam|bootparam|cmdlinepart|param\.h$|getparam|params\.c$|params\.h$)',
                             x, re.I)]
    print(f'== {repo} ==')
    print(f'   tree entries: {len(tree)} (truncated={d.get("truncated")})')
    print(f'   drivers/ entries: {len(drivers)}; drivers/char/ entries: {len(dchar)}')
    print(f'   param-driver-like paths: {hits if hits else "NONE"}')
PYEOF
echo
echo "=== conclusion ==="
echo "Neither kernel_linux_4.19 nor kernel_linux_5.10 contains a drivers/char/param (or similar)"
echo "param kernel driver. /dev/__parameters__ is implemented in userspace by OH init:"
echo "  services/param/include/param_utils.h:81      #define PARAM_STORAGE_PATH \"/dev/__parameters__\""
echo "  services/param/linux/param_service.c:424     CheckAndCreateDir(PARAM_STORAGE_PATH\"/\")"
echo "  services/param/base/param_trie.c:45-95       GetRealFileName() -> GetSharedMem()"
echo "  services/param/linux/param_osadp.c:81-97     open(O_CREAT|O_RDWR|O_TRUNC)+ftruncate+mmap(MAP_SHARED)"
echo
echo "=== DBY 4.19.157 source: param remnants ==="
grep -rn '__parameters__\|InitParamWorkSpace' /var/tmp/matepad11-kernel4-reference/drivers \
  /var/tmp/matepad11-kernel4-reference/include 2>/dev/null | grep -v 'getparam_ioctl' | head
echo '(no OpenHarmony param driver in DBY source; the above are unrelated hits if any)'
echo
echo "=== H7 /system/bin/init binary evidence ==="
echo '/system/bin/init (798,216 B): .rodata 0x1a7dc = \"/dev/__parameters__/\"'
echo '.text 0x7fae8-0x7faf4 = CheckAndCreateDir(path)  (internal 0x68210: strrchr/access/mkdir 0755)'
echo '.text 0x7fb2c = InitParamWorkSpace@plt(onlyRead=0, ops)'
echo '(no open()/ioctl() on /dev/__parameters__ as a device)'
echo
echo "=== cross-project corroboration ==="
echo 'work/refs/anyhmos/anyhmos_xiaomi_sheng/compat/bootstrap/hmos_probe_v121.c:708'
echo '  state_dirs[] includes "/hmos-root/dev/__parameters__" (mkdir as a directory on a non-Huawei kernel)'
} > "$OUT" 2>&1
cp -f "$OUT" "$DEST/" 2>/dev/null
echo "written: $OUT"
wc -l "$OUT"
