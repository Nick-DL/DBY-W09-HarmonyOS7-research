#!/bin/bash
# Collect build artifacts, hashes, version strings and the config comparison for
# the DBY-W09 HarmonyOS 7 kernel interface port report.
set -u
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
W=$ROOT/work/kernel-h7-port
OUT=/var/tmp/matepad11-kernel4-h7build
DEST=$ROOT/outputs/kernel-h7-port
mkdir -p "$DEST" "$W/logs"

rc=$(sed 's/.*=//' "$W/logs/build-exit.txt" 2>/dev/null || echo missing)
echo "build-exit: $rc"
if [ "$rc" != "0" ]; then
  echo "BUILD DID NOT SUCCEED - copying no artifacts"
  cp "$W/logs/kernel-h7-build.log" "$W/logs/kernel-h7-build.failed.log"
  exit 1
fi

copy() { src="$1"; name="$2"; cp -f "$src" "$DEST/$name" || return 1; }
copy "$OUT/arch/arm64/boot/Image.gz" Image.gz
copy "$OUT/System.map" System.map
copy "$OUT/.config" kernel.config
copy "$OUT/include/generated/utsrelease.h" utsrelease.h
copy "$OUT/Module.symvers" Module.symvers
if [ -f "$OUT/certs/signing_key.x509" ]; then
  copy "$OUT/certs/signing_key.x509" signing_key.x509
fi
cp -f "$W/logs/kernel-h7-build.log" "$W/logs/kernel-h7-objectcheck.log" "$DEST/" 2>/dev/null || true
cp -f "$W/logs/build-exit.txt" "$DEST/build-exit.txt" 2>/dev/null || true

# version strings from the built image
gzip -dc "$DEST/Image.gz" > /tmp/h7-vmlinux 2>/dev/null || cp "$OUT/arch/arm64/boot/Image.gz" /tmp/h7-vmlinux
{
  echo "UTS_RELEASE=$(cat "$DEST/utsrelease.h" | tr -d '\n')"
  echo -n 'linux_version='; gzip -dc "$DEST/Image.gz" 2>/dev/null | strings | grep -m1 '^Linux version' || \
      strings "$OUT/vmlinux" 2>/dev/null | grep -m1 '^Linux version' || echo 'not-found'
  echo -n 'kernel_size_bytes='; stat -c%s "$DEST/Image.gz"
  echo -n 'vmlinux_size_bytes='; stat -c%s "$OUT/vmlinux" 2>/dev/null || echo 0
  echo "boot_header_stock_kernel_size=22328120"
  echo -n 'image_sha256='; sha256sum "$DEST/Image.gz" | cut -d' ' -f1
} > "$W/logs/vermagic.txt" 2>&1
cp -f "$W/logs/vermagic.txt" "$DEST/vermagic.txt"

# manifest + hashes
cd "$DEST" || exit 1
sha256sum Image.gz System.map kernel.config utsrelease.h Module.symvers vermagic.txt > SHA256SUMS.tmp
if [ -f signing_key.x509 ]; then sha256sum signing_key.x509 >> SHA256SUMS.tmp; fi
mv SHA256SUMS.tmp SHA256SUMS

python3 - "$DEST" "$OUT" <<'PYEOF'
import hashlib, json, os, sys
from pathlib import Path
dest = Path(sys.argv[1]); out = Path(sys.argv[2])
files = []
for name in ['Image.gz', 'System.map', 'kernel.config', 'utsrelease.h',
             'Module.symvers', 'signing_key.x509', 'vermagic.txt']:
    p = dest / name
    if not p.exists():
        continue
    b = p.read_bytes()
    files.append({'file': name, 'bytes': len(b),
                  'sha256': hashlib.sha256(b).hexdigest()})
uts = (dest / 'utsrelease.h').read_text().strip() if (dest / 'utsrelease.h').exists() else ''
cfg = (dest / 'kernel.config').read_text(errors='replace') if (dest / 'kernel.config').exists() else ''
def cfgval(sym, default=None):
    for ln in cfg.splitlines():
        if ln.startswith(sym + '='):
            return ln.split('=', 1)[1]
        if ln.startswith('# ' + sym + ' is not set'):
            return 'n'
    return default
manifest = {
    'status': 'kernel-only-candidate-not-verified-on-device',
    'device': 'HUAWEI MatePad 11 DBY-W09 (SM8250/kona), HarmonyOS 4.3 baseline',
    'source': '/var/tmp/matepad11-kernel4-reference (yunsmall dby-w09-4.0, 4.19.157, '
              'commit eb8c37cfb11fbcd220c285dc0b62ac9affff0e23, +port patches)',
    'source_worktree': '/var/tmp/matepad11-kernel4-h7src',
    'build_dir': str(out),
    'files': files,
    'uts_release': uts,
    'config_highlights': {
        k: cfgval(k) for k in [
            'CONFIG_LOCALVERSION', 'CONFIG_MODULE_SIG_KEY', 'CONFIG_MODULE_SIG_ALL',
            'CONFIG_MODULE_SIG_FORCE', 'CONFIG_ANDROID_BINDERFS',
            'CONFIG_BINDER_SENDER_INFO', 'CONFIG_CRYPTO_ECDSA', 'CONFIG_CRYPTO_ECC',
            'CONFIG_ACCESS_TOKENID', 'CONFIG_FS_VERITY',
            'CONFIG_FS_VERITY_BUILTIN_SIGNATURES',
            'CONFIG_EROFS_FS_HUAWEI_EXTENSION', 'CONFIG_PID_NS', 'CONFIG_USER_NS',
            'CONFIG_DEVTMPFS', 'CONFIG_MODVERSIONS', 'CONFIG_PREEMPT', 'CONFIG_SMP',
            'CONFIG_PANIC_ON_REFCOUNT_ERROR',
        ]
    },
    'toolchain': {
        'clang': 'Ubuntu clang version 21.1.8 (6ubuntu1)',
        'ld': 'GNU ld (GNU Binutils for Ubuntu) 2.46 (aarch64-linux-gnu-ld)',
    },
    'signing': {
        'module_signing_key': 'newly generated certs/signing_key.pem',
        'private_key_archived': False,
        'oem_module_compatibility': 'not compatible; OEM modules are signed with an unavailable Huawei key',
    },
    'bootable_claim': False,
    'notes': [
        'Image.gz only; boot header v2 / separate ramdisk / DTBO assembly is out of scope and not done.',
        'MODULE_SIG_FORCE disabled and LOCALVERSION=-perf+ chosen only for first-boot experimentation.',
        'No device was flashed, rebooted or written by this task.',
    ],
}
(dest / 'manifest.json').write_text(json.dumps(manifest, indent=1, sort_keys=True) + '\n')
print('manifest written:', dest / 'manifest.json')
PYEOF

echo '=== artifacts ==='
ls -la "$DEST"
echo '=== vermagic.txt ==='
cat "$W/logs/vermagic.txt"
echo '=== SHA256SUMS ==='
cat "$DEST/SHA256SUMS"
