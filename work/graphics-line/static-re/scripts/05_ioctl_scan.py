#!/usr/bin/env python3
"""task-20: extract ioctl command constants + call-site context from H7 graphics libs.

Method: objdump -d; track current function label; find `bl ...<ioctl@plt>` call sites;
scan up to 14 preceding instructions for a w1 constant built with mov/movz/movk
(w1 is the request argument in the AArch64 syscall ABI used by libc wrappers).
Classify request by Linux _IOC encoding and known magic bytes.
"""
import json
import re
import subprocess
import sys
from pathlib import Path

OUT = Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/static-re')
ASM = OUT / 'asm'
EV = OUT / 'evidence'
ASM.mkdir(parents=True, exist_ok=True)

# magic byte -> (char, expected driver)
MAGIC = {
    0x64: ('d', 'DRM (msm_drm/techpack display)'),
    0x09: ('\\x09', 'KGSL (Adreno)'),
    0x69: ('i', 'ION (msm_ion)'),
    0x3e: ('>', 'sync_file (dma-fence)'),
    0x61: ('a', 'adsprpc'),
    0x48: ('H', 'dma-buf heaps (5.6 only; absent in DBY 4.19)'),
    0x46: ('F', 'fbdev (msm_drm fb0)'),
    0x62: ('b', 'binder (not used here)'),
    0x5f: ('_', 'various'),
    0x74: ('t', 'various'),
    0x76: ('v', 'various'),
    0x67: ('g', 'various'),
    0x66: ('f', 'fence/sync legacy?'),
    0x6d: ('m', 'various/msm'),
}
FB_CONSTANTS = {
    0x4600: 'FBIOGET_VSCREENINFO', 0x4601: 'FBIOPUT_VSCREENINFO',
    0x4602: 'FBIOGET_FSCREENINFO', 0x4611: 'FBIOBLANK', 0x4612: 'FBIOGETCMAP',
}


def classify(cmd):
    if cmd in FB_CONSTANTS:
        return FB_CONSTANTS[cmd], 'F', 'fbdev'
    direction = (cmd >> 30) & 3
    size = (cmd >> 16) & 0x3FFF
    magic = (cmd >> 8) & 0xFF
    nr = cmd & 0xFF
    ch, driver = MAGIC.get(magic, (f'\\x{magic:02x}', 'unknown'))
    return None, ch, f'dir={direction} size={size} nr=0x{nr:02x} magic=0x{magic:02x} ({ch}) -> {driver}'


def scan(path):
    try:
        p = subprocess.run(['aarch64-linux-gnu-objdump', '-d', '--no-show-raw-insn', path],
                           capture_output=True, text=True, errors='replace', timeout=600)
    except Exception as e:  # noqa: BLE001
        return {'error': str(e)}
    lines = p.stdout.splitlines()
    func = '?'
    sites = []
    for i, ln in enumerate(lines):
        m = re.match(r'^[0-9a-f]+ <(.+)>:', ln)
        if m:
            func = m.group(1)
        if 'ioctl' not in ln or ('bl' not in ln and 'blr' not in ln):
            continue
        # windows of preceding instructions
        w = lines[max(0, i - 16):i]
        cmd = None
        how = None
        for j in range(len(w) - 1, -1, -1):
            m2 = re.search(r'movk\s+w1, #(0x[0-9a-f]+), lsl #16', w[j])
            if m2:
                hi = int(m2.group(1), 16) << 16
                # find low part in preceding mov (w1 or x1) within 4 lines
                for k in range(j - 1, max(-1, j - 4), -1):
                    m3 = re.search(r'mov\s+(?:w1|x1), #(0x[0-9a-f]+)', w[k])
                    if m3:
                        cmd = hi | int(m3.group(1), 16)
                        how = f'mov+movk @func {func}'
                        break
                if cmd is not None:
                    break
            m4 = re.search(r'mov\s+(?:w1|x1), #(0x[0-9a-f]+)', w[j])
            if m4:
                cmd = int(m4.group(1), 16)
                how = f'mov imm @func {func}'
                break
        if cmd is None and 'ioctl' in ln:
            continue
        name, ch, desc = classify(cmd)
        sites.append({
            'func': func, 'addr': ln.strip().split(':')[0], 'cmd': f'0x{cmd:08x}',
            'name': name, 'magic_char': ch, 'class': desc, 'how': how,
            'call': ln.strip()[:160],
        })
        if len(sites) >= 400:
            break
    return {'lib': path, 'size': Path(path).stat().st_size, 'sites': sites}


def main():
    libs = sys.argv[1:]
    results = []
    for lib in libs:
        if not Path(lib).exists():
            results.append({'lib': lib, 'error': 'missing'})
            continue
        r = scan(lib)
        results.append(r)
        print(f"{Path(lib).name}: {len(r.get('sites', []))} ioctl sites, size {r.get('size')}", flush=True)
        # save asm snippets for sites with known magic (drm/kgsl/ion/fb/sync)
        interesting = [s for s in r.get('sites', []) if s['magic_char'] in ('d', '\\x09', 'i', '>', 'F', 'a')]
        if interesting:
            outp = ASM / (Path(lib).name + '.ioctl-sites.txt')
            with outp.open('w') as f:
                for s in interesting:
                    f.write(f"{s['cmd']} {s['name'] or ''} {s['class']} | {s['how']} | {s['func']} @ {s['addr']}\n")
    index = EV / '05-ioctl-sites.json'
    index.write_text(json.dumps(results, indent=1))
    # summary by lib/class
    print('\n=== summary ===')
    for r in results:
        if 'sites' not in r:
            print(Path(r['lib']).name, r.get('error'))
            continue
        seen = {}
        for s in r['sites']:
            key = (s['name'] or '', s['class'])
            seen[key] = seen.get(key, 0) + 1
        print(f"--- {Path(r['lib']).name}")
        for (name, cls), n in sorted(seen.items(), key=lambda kv: -kv[1])[:12]:
            print(f"   {n:3d}  {name:24s} {cls}")


if __name__ == '__main__':
    main()
