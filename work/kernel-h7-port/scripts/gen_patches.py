#!/usr/bin/env python3
"""Generate the final DBY-W09 4.19.157 HarmonyOS interface patches from the
port tree and write a SHA256 manifest."""
from pathlib import Path
import hashlib
import subprocess
import sys

PRI = Path('/var/tmp/matepad11-kernel4-h7pristine')
SRC = Path('/var/tmp/matepad11-kernel4-h7src')
OUT = Path(sys.argv[1] if len(sys.argv) > 1 else
           '/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/kernel-h7-port/patches')

PATCHES = {
    '0001-binder-sender-info-4.19.157.patch': [
        'drivers/android/Kconfig',
        'drivers/android/binder.c',
        'include/uapi/linux/android/binder.h',
    ],
    '0002-drm-master-native-uids-4.19.157.patch': [
        'drivers/gpu/drm/drm_ioctl.c',
    ],
    '0003-msm-gem-flush-new-pages-4.19.157.patch': [
        'techpack/display/msm/msm_gem.c',
    ],
    '0004-proc-dsmm-h7-4.19.157.patch': [
        'fs/proc/Makefile',
        'fs/proc/h7_dsmm.c',
    ],
    '0005-codesign-ecdsa-backport-4.19.157.patch': [
        'crypto/Kconfig',
        'crypto/Makefile',
        'crypto/ecc.c',
        'crypto/ecc.h',
        'crypto/ecc_curve_defs.h',
        'crypto/ecdsa.c',
        'crypto/ecdsasignature.asn1',
        'crypto/asymmetric_keys/public_key.c',
        'crypto/asymmetric_keys/x509_cert_parser.c',
        'crypto/asymmetric_keys/x509.asn1',
        'crypto/asymmetric_keys/pkcs7_parser.c',
        'crypto/asymmetric_keys/pkcs7_verify.c',
        'crypto/asymmetric_keys/x509_public_key.c',
        'include/crypto/ecdh.h',
        'include/linux/oid_registry.h',
        'include/uapi/linux/fsverity.h',
        'include/linux/code_sign.h',
        'fs/verity/enable.c',
        'fs/verity/fsverity_private.h',
        'fs/verity/open.c',
        'fs/verity/verify.c',
        'include/linux/fsverity.h',
        'fs/ext4/ioctl.c',
    ],
    '0006-fs-hmfs-wiring-4.19.157.patch': [
        'fs/Kconfig',
        'fs/Makefile',
    ],
}

OUT.mkdir(parents=True, exist_ok=True)
manifest = []
for name, files in PATCHES.items():
    chunks = []
    for f in files:
        a, b = PRI / f, SRC / f
        assert b.exists(), f'missing file in port tree: {f}'
        if not a.exists():
            r = subprocess.run(['diff', '-u', '--label', '/dev/null',
                                '--label', 'b/' + f, '/dev/null', str(b)],
                               capture_output=True, text=True)
            hdr = f'diff -u a/{f} b/{f}\n--- /dev/null\n+++ b/{f}\n'
            body = ''.join(r.stdout.splitlines(True)[2:])
            chunks.append(hdr + body)
        else:
            r = subprocess.run(['diff', '-u', '--label', 'a/' + f,
                                '--label', 'b/' + f, str(a), str(b)],
                               capture_output=True, text=True)
            if r.returncode != 1 and r.stdout:
                raise SystemExit(f'diff failed for {f}: {r.stderr}')
            if r.stdout:
                chunks.append(f'diff -u a/{f} b/{f}\n' + r.stdout)
    text = ''.join(chunks)
    assert text, f'empty patch {name}'
    (OUT / name).write_text(text)
    digest = hashlib.sha256(text.encode()).hexdigest()
    manifest.append((name, len(text.encode()), digest))
    print(f'{name}: {len(chunks)} files, {len(text)} bytes, sha256={digest}')

listing = ['DBY-W09 HarmonyOS 7 kernel interface port - patch manifest',
           'Base: /var/tmp/matepad11-kernel4-reference (yunsmall dby-w09-4.0,',
           '      4.19.157, commit eb8c37cfb11fbcd220c285dc0b62ac9affff0e23,',
           '      with 0001 binderfs refcount, 0002 export fixes, 0003 gsi packed)',
           'Apply with: patch -p1 < patch-file  (in source tree root)',
           '']
for name, size, digest in manifest:
    listing.append(f'{digest}  {name}  ({size} bytes)')
(OUT / 'SHA256SUMS').write_text('\n'.join(listing) + '\n')
print('wrote', OUT / 'SHA256SUMS')
