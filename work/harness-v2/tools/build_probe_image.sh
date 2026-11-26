#!/bin/bash
# Build a DBY-W09 "multi-probe" recovery_ramdisk test image for harness-v2.
#
# What it does (NO device access, nothing outside work/harness-v2 is written):
#   1. pick the reference launcher source work/boot-image/h7/h7_preinit_vNN.c
#      (latest version by default, read-only) and patch it:
#        - early_deadman(<plan deadman>)  -> shortens the wait before returning to Android
#        - a hook that forks /h7probe /probe-plan.txt right before the H7 init exec
#   2. compile the patched launcher + work/harness-v2/bin/h7probe.c
#   3. assemble an initramfs: /init /h7probe /probe-plan.txt + the usual LD_PRELOAD stubs
#      plus optional extra files (e.g. 2-3 init cfg variants for one-boot A/B tests)
#   4. gzip it and splice it as the ramdisk of the STOCK recovery_ramdisk image
#      (header of the stock image is preserved; only ramdisk_size is updated)
#   5. write a manifest with hashes + the exact flash/collect commands
#
# It NEVER flashes. Flashing stays in work/flash-session/run_recovery_test.ps1
# which the Lead already uses (-Image <img> -Tag <tag>).
#
# Usage:
#   bash build_probe_image.sh --tag <tag> --plan <plan.txt> [--deadman 150]
#        [--base <h7_preinit_vNN.c>] [--extra-file <hostfile>:/image/path]
#        [--allow-overrun] [--keep-going]
#
# Example:
#   bash work/harness-v2/tools/build_probe_image.sh \
#        --tag h7-mp1 --plan work/harness-v2/plans/01-example-multi-probe.txt \
#        --deadman 150
set -eu

HERE=$(cd "$(dirname "$0")/.." && pwd)
PROJ=${PROJ:-/mnt/d/MatePad11/HarmonyOS7-DBY-W09}
BI=${BI:-$PROJ/work/boot-image}
STOCKRD=${STOCKRD:-/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/recovery_ramdisk.img}
PART_BYTES=${PART_BYTES:-37748736}
CLANG=${CLANG:-clang}
CFLAGS="-target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector -fno-builtin -fuse-ld=lld -Wl,-e,_start"

TAG=""
PLAN=""
DEADMAN=150
BASE=""
ALLOW_OVERRUN=""
EXTRA_FILES=()

die() { echo "ERROR: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --tag) TAG="$2"; shift 2 ;;
    --plan) PLAN="$2"; shift 2 ;;
    --deadman) DEADMAN="$2"; shift 2 ;;
    --base) BASE="$2"; shift 2 ;;
    --extra-file) EXTRA_FILES+=("$2"); shift 2 ;;
    --allow-overrun) ALLOW_OVERRUN="--allow-overrun"; shift ;;
    -h|--help) sed -n '2,40p' "$0"; exit 0 ;;
    *) die "unknown argument: $1" ;;
  esac
done

[ -n "$TAG" ] || die "--tag is required (e.g. --tag h7-mp1)"
[ -n "$PLAN" ] || die "--plan is required (see work/harness-v2/plans/)"
PLAN_ABS=$(cd "$(dirname "$PLAN")" && pwd)/$(basename "$PLAN")
[ -f "$PLAN_ABS" ] || die "plan not found: $PLAN"
[ -f "$STOCKRD" ] || die "stock recovery_ramdisk not found: $STOCKRD"

if [ -z "$BASE" ]; then
  BASE=$(ls "$BI"/h7/h7_preinit_v*.c 2>/dev/null | sed 's/.*h7_preinit_v//; s/\.c$//' | sort -n | tail -1)
  [ -n "$BASE" ] || die "no h7_preinit_v*.c found under $BI/h7"
  BASE="$BI/h7/h7_preinit_v$BASE.c"
fi
[ -f "$BASE" ] || die "base launcher not found: $BASE"

OUT="$HERE/build/$TAG"
TREE="$OUT/initramfs"
rm -rf "$OUT"
mkdir -p "$TREE"
echo "=== harness-v2 build: tag=$TAG ==="
echo "base launcher : $BASE"
echo "plan          : $PLAN_ABS"
echo "deadman       : ${DEADMAN}s"
echo "out           : $OUT"

# ---------------------------------------------------------------- validate plan
echo "=== [1/6] validate plan ==="
python3 "$HERE/tools/validate_plan.py" "$PLAN_ABS" --deadman "$DEADMAN" $ALLOW_OVERRUN || die "plan validation failed"
python3 "$HERE/tools/validate_plan.py" "$PLAN_ABS" --deadman "$DEADMAN" $ALLOW_OVERRUN --json > "$OUT/plan.json"

# ---------------------------------------------------------------- patch launcher
echo "=== [2/6] patch launcher (deadman + probe hook) ==="
PATCHED="$OUT/h7_preinit_${TAG}.c"
python3 "$HERE/tools/patch_init_c.py" --base "$BASE" --out "$PATCHED" --deadman "$DEADMAN" \
  || die "launcher patch failed"
sha256sum "$BASE" "$PATCHED" | tee "$OUT/launcher-hashes.txt"

# ---------------------------------------------------------------- compile
echo "=== [3/6] compile launcher + h7probe ==="
$CLANG $CFLAGS -I"$BI/h7" -o "$OUT/init" "$PATCHED" 2> "$OUT/compile.log" \
  || { tail -40 "$OUT/compile.log"; die "launcher compile failed"; }
$CLANG $CFLAGS -o "$HERE/bin/h7probe" "$HERE/bin/h7probe.c" 2> "$OUT/compile-h7probe.log" \
  || { tail -40 "$OUT/compile-h7probe.log"; die "h7probe compile failed"; }
ls -la "$OUT/init" "$HERE/bin/h7probe"

# ---------------------------------------------------------------- assemble tree
echo "=== [4/6] assemble initramfs ==="
cp "$OUT/init" "$TREE/init"
cp "$HERE/bin/h7probe" "$TREE/h7probe"
cp "$PLAN_ABS" "$TREE/probe-plan.txt"
printf 'harness-v2 tag=%s\nplan_sha256=%s\ndeadman=%s\n' \
  "$TAG" "$(sha256sum "$PLAN_ABS" | cut -d' ' -f1)" "$DEADMAN" > "$TREE/harness-v2.txt"

# the launcher copies these fixed names from the initramfs root into the H7
# overlay; copy whichever stubs exist in the reference image dir
copy_stub() {
  local src="$1" dst="$2"
  if [ -f "$BI/h7/stubs/$src" ]; then
    cp "$BI/h7/stubs/$src" "$TREE/$dst"
  else
    echo "  WARN: stub missing in reference tree: $BI/h7/stubs/$src (launcher tolerates it)"
  fi
}
copy_stub libinit_bootDetector.z.so stub_bootdetector.so
copy_stub libh7trace_lite.so       trace_lite.so
copy_stub reboot_trap.so           reboot_trap.so
copy_stub kick_pid1.so             kick_pid1.so
copy_stub libload_policy_stub.so   libload_policy_stub.so

for ef in "${EXTRA_FILES[@]+"${EXTRA_FILES[@]}"}"; do
  host="${ef%%:*}"
  dest="${ef#*:}"
  [ -f "$host" ] || die "--extra-file host not found: $host"
  case "$dest" in /*) ;; *) die "--extra-file dest must be absolute inside the image: $dest" ;; esac
  mkdir -p "$TREE$(dirname "$dest")"
  cp "$host" "$TREE$dest"
  echo "  extra file: $host -> $dest"
done
chmod 755 "$TREE/init"
find "$TREE" -type f | sort | while read -r f; do printf '  %-40s %s\n' "${f#$TREE}" "$(stat -c%s "$f")"; done

# ---------------------------------------------------------------- pack + image
echo "=== [5/6] pack cpio.gz + splice stock recovery_ramdisk header ==="
python3 "$HERE/tools/pack_initrd.py" "$TREE" "/var/tmp/h7-$TAG.cpio" | tee "$OUT/pack.log"
gzip -9 -n -c "/var/tmp/h7-$TAG.cpio" > "/var/tmp/h7-$TAG.cpio.gz"
IMG="$OUT/recovery_ramdisk-harness-$TAG.img"
python3 - "$STOCKRD" "/var/tmp/h7-$TAG.cpio.gz" "$IMG" "$PART_BYTES" <<'PY'
import gzip, hashlib, pathlib, struct, sys
stock = pathlib.Path(sys.argv[1]).read_bytes()
gz = pathlib.Path(sys.argv[2]).read_bytes()
outp = pathlib.Path(sys.argv[3])
part = int(sys.argv[4])
assert stock[:8] == b'ANDROID!', 'stock recovery_ramdisk is not ANDROID! image'
fields = list(struct.unpack_from('<10I', stock, 8))
page = fields[7]
hdr = bytearray(stock[:page])
old_ramdisk = struct.unpack_from('<I', hdr, 16)[0]
struct.pack_into('<I', hdr, 16, len(gz))
img = bytes(hdr) + gz
if len(img) > part:
    raise SystemExit('image too large: %d > partition %d' % (len(img), part))
img += b'\0' * (part - len(img))
outp.write_bytes(img)
d = gzip.decompress(img[page:page + len(gz)])
assert d[:6] == b'070701', 'ramdisk is not a newc cpio'
print('stock page=%d old_ramdisk=%d new_ramdisk=%d cpio=%d image=%d bytes'
      % (page, old_ramdisk, len(gz), len(d), len(img)))
print('sha256=%s' % hashlib.sha256(img).hexdigest())
PY
sha256sum "$IMG" | tee "$OUT/image-hash.txt"

# ---------------------------------------------------------------- manifest
echo "=== [6/6] manifest + next commands ==="
python3 - "$OUT" "$TAG" "$BASE" "$PATCHED" "$PLAN_ABS" "$DEADMAN" "$IMG" <<'PY'
import hashlib, json, pathlib, sys, datetime
out, tag, base, patched, plan, deadman, img = sys.argv[1:8]
def sha(p):
    return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
man = {
    'harness': 'work/harness-v2',
    'tag': tag,
    'created': datetime.datetime.now().astimezone().isoformat(timespec='seconds'),
    'deadman_seconds': int(deadman),
    'base_launcher': base, 'base_launcher_sha256': sha(base),
    'patched_launcher': patched, 'patched_launcher_sha256': sha(patched),
    'plan': plan, 'plan_sha256': sha(plan),
    'h7probe_sha256': sha(str(pathlib.Path(patched).parent.parent.parent / 'bin' / 'h7probe')),
    'image': img, 'image_sha256': sha(img), 'image_size': pathlib.Path(img).stat().st_size,
    'constraints': [
        'only recovery_ramdisk is flashed; boot/ramdisk/dtbo/super/userdata are never touched',
        'no fastboot boot; no device commands are run by this builder',
        'build outputs stay under work/harness-v2/build/<tag>/',
    ],
    'next': {
        'flash_and_poll': 'powershell -ExecutionPolicy Bypass -File work\\flash-session\\run_recovery_test.ps1 '
                          '-Image <abs image> -Tag <tag>',
        'collect_report': 'powershell -ExecutionPolicy Bypass -File work\\harness-v2\\collect\\collect_and_report.ps1 '
                          '-Tag <tag>',
    },
}
p = pathlib.Path(out) / 'manifest.json'
p.write_text(json.dumps(man, indent=2, ensure_ascii=False), encoding='utf-8')
print('wrote %s' % p)
print(json.dumps(man['next'], indent=1))
PY
echo "$TAG" > "$HERE/build/LATEST"
echo "=== DONE: $IMG ==="
echo "Next (Lead, on device):"
echo "  1) powershell -ExecutionPolicy Bypass -File \"$PROJ/work/flash-session/run_recovery_test.ps1\" -Image \"$IMG\" -Tag $TAG"
echo "  2) powershell -ExecutionPolicy Bypass -File \"$HERE/collect/collect_and_report.ps1\" -Tag $TAG"
