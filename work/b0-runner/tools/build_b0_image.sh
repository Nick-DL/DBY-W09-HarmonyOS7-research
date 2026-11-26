#!/bin/bash
# Build a ready-to-flash B0 (side-car runner) recovery_ramdisk test image, offline.
#
# It writes ONLY under work/b0-runner/build/ and never touches the device or
# work/boot-image sources. Pipeline:
#   1. ensure build/b0runner exists (calls tools/build_b0_runner.sh --check)
#   2. patch a copy of the latest h7_preinit_vNN.c with the B0 spawn hook
#      (integration/patch_b0_runner.py; boot-image stays read-only)
#   3. compile the patched preinit (freestanding aarch64) + harness-v2 h7probe
#   4. assemble initramfs: /init /b0runner /h7probe /probe-plan.txt + LD_PRELOAD
#      stubs (+ optional /b0-runner.args)
#   5. newc-cpio + gzip, splice as ramdisk into the stock recovery_ramdisk image
#   6. write manifest.json + hashes + exact next commands (flash is the Lead's job)
#
# Usage:
#   bash work/b0-runner/tools/build_b0_image.sh [--tag b0-m1] [--base <preinit.c>]
#       [--plan <probe-plan.txt>] [--deadman 170] [--runner-args "--all --duration 150"]
#
# The resulting image is recovery_ramdisk only -- safe test channel per the
# project constraints (never writes boot/ramdisk/dtbo/super/userdata).
set -eu

ROOT=${ROOT:-/mnt/d/MatePad11/HarmonyOS7-DBY-W09}
B0=$ROOT/work/b0-runner
BI=$ROOT/work/boot-image
HV2=$ROOT/work/harness-v2
STOCKRD=${STOCKRD:-/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/recovery_ramdisk.img}
PART_BYTES=${PART_BYTES:-37748736}
CLANG=${CLANG:-clang}
CFLAGS="-target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector \
        -fno-builtin -fuse-ld=lld -Wl,-e,_start"

TAG="b0-m2"
BASE=""
PLAN="$B0/plans/b0-m2-probe-plan.txt"
DEADMAN=200
RUNNER_ARGS=""

die() { echo "ERROR: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --tag) TAG="$2"; shift 2 ;;
    --base) BASE="$2"; shift 2 ;;
    --plan) PLAN="$2"; shift 2 ;;
    --deadman) DEADMAN="$2"; shift 2 ;;
    --runner-args) RUNNER_ARGS="$2"; shift 2 ;;
    -h|--help) sed -n '2,30p' "$0"; exit 0 ;;
    *) die "unknown argument: $1" ;;
  esac
done

[ -f "$STOCKRD" ] || die "stock recovery_ramdisk not found: $STOCKRD"
[ -f "$PLAN" ] || die "probe plan not found: $PLAN"
if [ -z "$BASE" ]; then
  BASE=$(ls "$BI"/h7/h7_preinit_v*.c 2>/dev/null | sed 's/.*h7_preinit_v//; s/\.c$//' | sort -n | tail -1)
  [ -n "$BASE" ] || die "no h7_preinit_v*.c under $BI/h7"
  BASE="$BI/h7/h7_preinit_v$BASE.c"
fi
[ -f "$BASE" ] || die "base preinit not found: $BASE"

OUT="$B0/build/image-$TAG"
TREE="$OUT/initramfs"
rm -rf "$OUT"
mkdir -p "$TREE"

echo "=== B0 image build: tag=$TAG ==="
echo "base preinit : $BASE"
echo "probe plan   : $PLAN"
echo "deadman      : ${DEADMAN}s"
echo "out          : $OUT"

# ---------------------------------------------------------------- 1. runner
echo "=== [1/8] ensure b0runner ==="
if [ ! -f "$B0/build/b0runner" ]; then
  bash "$B0/tools/build_b0_runner.sh" --check || die "runner build failed"
else
  bash "$B0/tools/build_b0_runner.sh" --check || die "runner build/check failed"
fi

# ---------------------------------------------------------------- 2. plan
echo "=== [2/8] validate probe plan ==="
if [ -f "$HV2/tools/validate_plan.py" ]; then
  python3 "$HV2/tools/validate_plan.py" "$PLAN" --deadman "$DEADMAN" \
    || die "probe plan rejected by harness-v2 validator"
else
  echo "  WARN: validate_plan.py missing; skipping plan validation"
fi

# ---------------------------------------------------------------- 3. B0 patch
echo "=== [3/8] snapshot base preinit (race-free) ==="
# Lead may be editing h7_preinit_vNN.c concurrently; snapshot it first and build
# only from the snapshot, recording its hash in the manifest.
BASE_SNAP="$OUT/base_preinit_snapshot.c"
cp "$BASE" "$BASE_SNAP"
sha256sum "$BASE_SNAP" | tee "$OUT/base-snapshot-hash.txt"
echo "  base path    : $BASE"
echo "  base snapshot: $BASE_SNAP"

echo "=== [3/8] patch preinit (B0 hook, strip any direct-samgr probe) ==="
B0PATCHED="$OUT/h7_preinit_${TAG}_b0.c"
python3 "$B0/integration/patch_b0_runner.py" \
  --base "$BASE_SNAP" --out "$B0PATCHED" --strip-probe \
  --diff-out "$B0/integration/preinit-b0-runner.patch" \
  || die "preinit B0 patch failed"

# chain the harness-v2 hook (shortens deadman + spawns /h7probe). The harness
# anchor is preserved by the B0 patch, so both hooks can coexist (verified by
# tools/verify_integration.sh).
echo "=== [3/8] chain harness-v2 hook (deadman=$DEADMAN + /h7probe) ==="
PATCHED="$OUT/h7_preinit_${TAG}.c"
if [ -f "$HV2/tools/patch_init_c.py" ]; then
  python3 "$HV2/tools/patch_init_c.py" --base "$B0PATCHED" --out "$PATCHED" \
    --deadman "$DEADMAN" --probe /h7probe --plan /probe-plan.txt \
    || die "harness-v2 chained patch failed"
else
  echo "  WARN: patch_init_c.py missing; image will keep original deadman and no /h7probe hook"
  cp "$B0PATCHED" "$PATCHED"
fi
sha256sum "$BASE" "$BASE_SNAP" "$B0PATCHED" "$PATCHED" | tee "$OUT/launcher-hashes.txt"

# ---------------------------------------------------------------- 4. compile
echo "=== [4/8] compile patched preinit + h7probe ==="
$CLANG $CFLAGS -I"$BI/h7" -o "$OUT/init" "$PATCHED" 2> "$OUT/compile.log" \
  || { tail -40 "$OUT/compile.log"; die "preinit compile failed"; }
[ -s "$OUT/compile.log" ] && { echo "--- compiler diagnostics ---"; cat "$OUT/compile.log"; }
$CLANG $CFLAGS -o "$OUT/h7probe" "$HV2/bin/h7probe.c" 2> "$OUT/compile-h7probe.log" \
  || { tail -40 "$OUT/compile-h7probe.log"; die "h7probe compile failed"; }
file "$OUT/init" "$OUT/h7probe" | tee -a "$OUT/launcher-hashes.txt"

# ---------------------------------------------------------------- 5. tree
echo "=== [5/8] assemble initramfs ==="
cp "$OUT/init" "$TREE/init"
cp "$B0/build/b0runner" "$TREE/b0runner"
chmod 755 "$TREE/init" "$TREE/b0runner"
cp "$OUT/h7probe" "$TREE/h7probe"
chmod 755 "$TREE/h7probe"
cp "$PLAN" "$TREE/probe-plan.txt"
printf 'b0-runner tag=%s\nplan_sha256=%s\ndeadman=%s\nrunner_sha256=%s\n' \
  "$TAG" "$(sha256sum "$PLAN" | cut -d' ' -f1)" "$DEADMAN" \
  "$(sha256sum "$B0/build/b0runner" | cut -d' ' -f1)" > "$TREE/b0-runner.txt"
if [ -n "$RUNNER_ARGS" ]; then
  printf '%s\n' "$RUNNER_ARGS" > "$TREE/b0-runner.args"
  echo "  runner args : $RUNNER_ARGS"
fi
copy_stub() {
  local src="$1" dst="$2"
  if [ -f "$BI/h7/stubs/$src" ]; then
    cp "$BI/h7/stubs/$src" "$TREE/$dst"
    chmod 755 "$TREE/$dst"
  else
    echo "  WARN: stub missing: $BI/h7/stubs/$src"
  fi
}
copy_stub libinit_bootDetector.z.so stub_bootdetector.so
copy_stub libh7trace_lite.so       trace_lite.so
copy_stub reboot_trap.so           reboot_trap.so
copy_stub kick_pid1.so             kick_pid1.so
copy_stub libload_policy_stub.so   libload_policy_stub.so
find "$TREE" -type f | sort | while read -r f; do
  printf '  %-34s %8s\n' "${f#$TREE/}" "$(stat -c%s "$f")"
done

# ---------------------------------------------------------------- 5. cpio+gz
echo "=== [6/8] pack newc cpio + gzip ==="
python3 - "$TREE" "$OUT/ramdisk.cpio" <<'PY'
import os, stat, sys

tree, out = sys.argv[1], sys.argv[2]

def cpio_entries(root):
    items = []
    for dirpath, dirnames, filenames in os.walk(root):
        rel = os.path.relpath(dirpath, root)
        if rel == '.':
            rel = ''
        for d in sorted(dirnames):
            items.append(os.path.join(rel, d) + '/')
        for f in sorted(filenames):
            p = os.path.join(rel, f)
            if os.path.islink(os.path.join(root, p)):
                items.append(p)
            else:
                items.append(p)
    return sorted(items, key=lambda p: (p.rstrip('/').count('/'), p))

buf = bytearray()
ino = 1

def norm_mode(rel, st):
    """DrvFs under /mnt/d reports 0777 for everything, so infer a stable mode
    from the entry name instead of trusting st_mode."""
    name = os.path.basename(rel.rstrip('/'))
    if stat.S_ISDIR(st.st_mode):
        return stat.S_IFDIR | 0o755
    if stat.S_ISLNK(st.st_mode):
        return stat.S_IFLNK | 0o777
    if name in ('init', 'b0runner', 'h7probe') or name.endswith('.so'):
        return stat.S_IFREG | 0o755
    return stat.S_IFREG | 0o644

for rel in cpio_entries(tree):
    full = os.path.join(tree, rel)
    st = os.lstat(full)
    name = rel.encode()
    if stat.S_ISDIR(st.st_mode):
        data = b''
    elif stat.S_ISLNK(st.st_mode):
        data = os.readlink(full).encode()
    else:
        with open(full, 'rb') as fh:
            data = fh.read()
    mode = norm_mode(rel, st)
    fields = [ino, mode, 0, 0, 1, int(st.st_mtime), len(data), 0, 0, 0, 0,
              len(name) + 1, 0]
    buf += b'070701' + b''.join(b'%08x' % f for f in fields) + name + b'\0'
    while len(buf) % 4:
        buf += b'\0'
    buf += data
    while len(buf) % 4:
        buf += b'\0'
    ino += 1
# trailer
fields = [0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, len(b'TRAILER!!!') + 1, 0]
buf += b'070701' + b''.join(b'%08x' % f for f in fields) + b'TRAILER!!!\0'
while len(buf) % 4:
    buf += b'\0'
open(out, 'wb').write(buf)
print('cpio: %d bytes, %d entries' % (len(buf), ino - 1))
PY
gzip -9 -n -c "$OUT/ramdisk.cpio" > "$OUT/ramdisk.cpio.gz"

# ---------------------------------------------------------------- 6. splice
echo "=== [7/8] splice stock recovery_ramdisk header ==="
IMG="$OUT/recovery_ramdisk-b0-$TAG.img"
python3 - "$STOCKRD" "$OUT/ramdisk.cpio.gz" "$IMG" "$PART_BYTES" <<'PY'
import gzip, hashlib, pathlib, struct, sys
stock = pathlib.Path(sys.argv[1]).read_bytes()
gz = pathlib.Path(sys.argv[2]).read_bytes()
outp = pathlib.Path(sys.argv[3])
part = int(sys.argv[4])
assert stock[:8] == b'ANDROID!', 'stock recovery_ramdisk is not ANDROID!'
fields = list(struct.unpack_from('<10I', stock, 8))
page = fields[7]
hdr = bytearray(stock[:page])
old = struct.unpack_from('<I', hdr, 16)[0]
struct.pack_into('<I', hdr, 16, len(gz))
img = bytes(hdr) + gz
if len(img) > part:
    raise SystemExit('image too large: %d > %d' % (len(img), part))
img += b'\0' * (part - len(img))
outp.write_bytes(img)
d = gzip.decompress(img[page:page + len(gz)])
assert d[:6] == b'070701', 'ramdisk is not newc cpio'
print('stock page=%d old_ramdisk=%d new_ramdisk=%d cpio=%d image=%d'
      % (page, old, len(gz), len(d), len(img)))
print('sha256=%s' % hashlib.sha256(img).hexdigest())
PY
sha256sum "$IMG" | tee "$OUT/image-hash.txt"

# ---------------------------------------------------------------- 7. manifest
echo "=== [8/8] manifest ==="
python3 - "$OUT" "$TAG" "$BASE" "$BASE_SNAP" "$B0PATCHED" "$PATCHED" "$PLAN" "$DEADMAN" "$IMG" <<'PY'
import hashlib, json, pathlib, sys, datetime
out, tag, base, basesnap, b0patched, patched, plan, deadman, img = sys.argv[1:10]
def sha(p):
    return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()
man = {
    'b0_runner': 'work/b0-runner',
    'tag': tag,
    'created': datetime.datetime.now().astimezone().isoformat(timespec='seconds'),
    'deadman_seconds': int(deadman),
    'hooks': ['B0RUNNER_HOOK (spawns /b0runner)', 'HARNESS_V2_PROBE_HOOK (spawns /h7probe)'],
    'base_preinit': base,
    'base_preinit_sha256': sha(basesnap),
    'base_preinit_snapshot': basesnap,
    'b0_patched_preinit': b0patched, 'b0_patched_preinit_sha256': sha(b0patched),
    'patched_preinit': patched, 'patched_preinit_sha256': sha(patched),
    'probe_plan': plan, 'probe_plan_sha256': sha(plan),
    'b0runner_sha256': sha(str(pathlib.Path(out) / '..' / 'b0runner')).strip(),
    'image': img, 'image_sha256': sha(img),
    'image_size': pathlib.Path(img).stat().st_size,
    'services': ['samgr', 'hdf_devmgr', 'composer_host', 'allocator_host',
                 'render_service', 'foundation', 'appspawn'],
    'runner_defaults': {'delay_ms': 15000, 'step_delay_ms': 2000},
    'expected_evidence': {
        'runner_log': '/cache/h7-bringup/b0-runner.log (from the Android side; '
                      'harness-v2 pulls raw/cache-h7-bringup/)',
        'service_logs': ['/cache/h7-bringup/b0-samgr.log',
                         '/cache/h7-bringup/b0-hdf_devmgr.log',
                         '/cache/h7-bringup/b0-composer_host.log',
                         '/cache/h7-bringup/b0-allocator_host.log',
                         '/cache/h7-bringup/b0-render_service.log',
                         '/cache/h7-bringup/b0-foundation.log',
                         '/cache/h7-bringup/b0-appspawn.log'],
        'status_file': '/cache/h7-bringup/b0-status.txt',
        'probe_log': '/cache/h7-bringup/probe-b0m2.log',
        'kmsg_marks': '[B0RUN] ... / [H7PROBE] ... / [H7MLOG] b0runner pid=...',
        'success_evidence': [
            'regression: samgr alive with binder fds (M1)',
            'hdf_devmgr alive OR its log shows the DBY/Kirin HDF driver gap',
            'foundation alive long enough to load libbms/libwms (or explains its blocker)',
            'appspawn socket /dev/unix/socket/AppSpawn created + process alive',
            'b0-runner.log devfix summary shows mandatory /dev nodes present',
        ],
    },
    'constraints': [
        'only recovery_ramdisk is flashed; boot/ramdisk/dtbo/super/userdata untouched',
        'no fastboot boot; no device command is run by this builder',
        'build outputs stay under work/b0-runner/build/',
    ],
    'next': {
        'flash_poll': 'powershell -ExecutionPolicy Bypass -File work\\flash-session\\run_recovery_test.ps1 '
                       '-Image <abs image> -Tag %s' % tag,
        'collect_report': 'powershell -ExecutionPolicy Bypass -File work\\harness-v2\\collect\\collect_and_report.ps1 '
                          '-Tag %s' % tag,
        'alt_harness_v2': 'bash work/harness-v2/tools/build_probe_image.sh --tag %s '
                          '--plan %s --deadman %s --base <patched preinit> '
                          '--extra-file work/b0-runner/build/b0runner:/b0runner' % (tag, plan, deadman),
    },
}
p = pathlib.Path(out) / 'manifest.json'
p.write_text(json.dumps(man, indent=2, ensure_ascii=False), encoding='utf-8')
print('wrote %s' % p)
print(json.dumps(man['next'], indent=1))
PY
echo "=== DONE: $IMG ==="
echo "Next (Lead, on device):"
echo "  1) powershell -ExecutionPolicy Bypass -File $ROOT/work/flash-session/run_recovery_test.ps1 -Image $IMG -Tag $TAG"
echo "  2) powershell -ExecutionPolicy Bypass -File $ROOT/work/harness-v2/collect/collect_and_report.ps1 -Tag $TAG"
