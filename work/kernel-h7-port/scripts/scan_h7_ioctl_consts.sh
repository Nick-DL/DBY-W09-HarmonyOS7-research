#!/bin/bash
# Disassemble selected H7 donor libraries and recover ioctl request numbers from
# the instruction stream (movz/movk pairs feeding x1). Read-only analysis.
set -e
OUT=/var/tmp/wki-probe
python3 - "$OUT" <<'PYEOF'
import re, subprocess, sys, pathlib
out = pathlib.Path(sys.argv[1])
targets = ['libipc', 'libipc_single', 'libdbinder', 'code_sign_lib',
           'fsverity_lib', 'dsmm', 'initbin']
known = {
    'BINDER_GET_SENDER_INFO(32)': 0xc0286220,
    'BINDER_GET_ACCESS_TOKEN(31)': 0xc020621f,
    'BINDER_FEATURE_SET(30)': 0xc008621e,
    'FS_IOC_ENABLE_VERITY': 0x40806685,
    'FS_IOC_ENABLE_CODE_SIGN': 0x408066c8,
    'FS_IOC_GETFLAGS': 0x80086601,
    'FS_IOC_MEASURE_VERITY': 0xc0106682,
}
for t in targets:
    f = out / t
    if not f.exists():
        print(f'== {t}: MISSING')
        continue
    dis = subprocess.run(['aarch64-linux-gnu-objdump', '-d', '--no-show-raw-insn', str(f)],
                         capture_output=True, text=True, errors='replace').stdout
    lines = dis.splitlines()
    print(f'== {t} ({f.stat().st_size} bytes, {len(lines)} disasm lines)')
    found = 0
    for i, l in enumerate(lines):
        if not re.search(r'bl\s+[0-9a-f]+ <\w*ioctl\w*@plt>', l):
            continue
        vals = {}
        for j in range(max(0, i - 14), i):
            mm = re.search(r'\b(mov|movz|movk)\s+(w\d+|x\d+), #(0x[0-9a-f]+)', lines[j])
            if not mm:
                continue
            reg, val = mm.group(2), int(mm.group(3), 16)
            sh = re.search(r'lsl #(\d+)', lines[j])
            if mm.group(1) == 'movk' and sh:
                vals[reg] = vals.get(reg, 0) | (val << int(sh.group(1)))
            else:
                vals[reg] = val
        wide = {r: v for r, v in vals.items() if v > 0xffff}
        tag = ''
        for k, v in known.items():
            if v in wide.values() or v in vals.values():
                tag += f' MATCH:{k}'
        if wide or tag:
            print(f'   ioctl@{l.strip().split(":")[0]} regs={[hex(v) for v in wide.values()]}{tag}')
            found += 1
        if found > 40:
            break
    # also scan plain mov pairs in whole stream for known constants in any register
    consts = set()
    for l in lines:
        for mm in re.finditer(r'#(0x[0-9a-f]{6,8})', l):
            v = int(mm.group(1), 16)
            if v in known.values():
                consts.add(v)
    if consts:
        print('   raw constant literals found:', [hex(c) for c in sorted(consts)],
              [k for k, v in known.items() if v in consts])
PYEOF
