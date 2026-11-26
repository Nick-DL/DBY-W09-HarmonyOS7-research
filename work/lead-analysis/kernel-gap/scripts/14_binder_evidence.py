#!/usr/bin/env python3
"""Compact binder-ABI evidence sheets for the kernel-gap report.

H7 side : libipc_single.z.so -> recover BINDER_* ioctl constants and the
          BinderInvoker functions that issue them (static disassembly).
DBY side: 4.19 Huawei binder UAPI + feature-bit defines from the kernel source.
"""
import re
import subprocess
from pathlib import Path

DATA = Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-gap/data')
H7_LIB = '/var/tmp/w10sys/system/lib64/platformsdk/libipc_single.z.so'
DBY_UAPI = Path('/var/tmp/matepad11-kernel4-reference/include/uapi/linux/android/binder.h')
DBY_BINDER = Path('/var/tmp/matepad11-kernel4-reference/drivers/android/binder.c')

KNOWN = {
    0xc020621f: 'BINDER_GET_ACCESS_TOKEN (b/31, size 32)',
    0xc0286220: 'BINDER_GET_SENDER_INFO (b/32, size 40)',
    0xc008621e: 'BINDER_FEATURE_SET (b/30, size 8)',
}

out = ['# H7 binder ioctl evidence (static disassembly)', f'file: {H7_LIB}', '']
found = []
if Path(H7_LIB).exists():
    dis = subprocess.run(['aarch64-linux-gnu-objdump', '-d', '--no-show-raw-insn', H7_LIB],
                         capture_output=True, text=True, errors='replace').stdout
    lines = dis.splitlines()
    cur_func = '?'
    for i, ln in enumerate(lines):
        m = re.match(r'^[0-9a-f]+ <(.+)>:', ln)
        if m:
            cur_func = m.group(1)
        mm = re.search(r'mov\s+(w\d+), #(0x[0-9a-f]+)', ln)
        if not mm:
            continue
        reg, low = mm.group(1), int(mm.group(2), 16)
        for j in range(i + 1, min(i + 4, len(lines))):
            m2 = re.search(r'movk\s+' + reg + r', #(0x[0-9a-f]+), lsl #16', lines[j])
            if not m2:
                continue
            const = (int(m2.group(1), 16) << 16) | low
            if const in KNOWN:
                addr = ln.strip().split(':')[0]
                found.append((const, KNOWN[const], cur_func, addr))
            break
    seen = set()
    for const, name, func, addr in found:
        if (const, func) in seen:
            continue
        seen.add((const, func))
        out.append(f'- {const:#010x} {name}')
        out.append(f'    function: {func}')
        out.append(f'    first mov: .text {addr}')
else:
    out.append('(lib not found)')

out += ['', '## DBY 4.19 UAPI binder ioctls (source)', '']
if DBY_UAPI.exists():
    for ln in DBY_UAPI.read_text().splitlines():
        if '#define BINDER_' in ln:
            out.append(ln.strip())
out += ['', '## DBY binder Huawei/OpenHarmony feature bits (source)', '']
if DBY_BINDER.exists():
    for ln in DBY_BINDER.read_text().splitlines():
        if ('FEATURE_VALUE' in ln or 'BINDER_CURRENT_FEATURE_SET' in ln
                or 'ENABLE_ACCESS_TOKENID' in ln or 'ENABLE_BINDER_SENDER_INFO' in ln):
            out.append(ln.strip())
out += ['', '## Interpretation', '',
        '- DBY 4.19 Huawei binder implements BINDER_FEATURE_SET(b/30), BINDER_GET_ACCESS_TOKEN(b/31);',
        '- BINDER_GET_SENDER_INFO(b/32) is NOT implemented by DBY stock kernel;',
        '  the H7 libipc BinderInvoker::GetSenderInfo call therefore returns -EINVAL,',
        '  and the current feature-set bitmask only advertises ACCESS_TOKENID (bit 0).',
        '  Kernel patch 0001 of outputs/kernel-h7-port adds b/32 + feature bit 2.']
(DATA / 'h7-binder-ioctl-evidence.md').write_text('\n'.join(out) + '\n')
print('\n'.join(out[:50]))
