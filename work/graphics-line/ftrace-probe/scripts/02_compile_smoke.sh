#!/bin/bash
# task-24: host-side compile smoke test + uprobe offset verification (v2).
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
D=$P/work/graphics-line/ftrace-probe
EV=$D/evidence
mkdir -p "$EV"
{
echo "=== compile smoke test ($(date -u +%FT%TZ)) ==="
clang --target=aarch64-linux-gnu -nostdlib -ffreestanding -fno-builtin \
  -fno-stack-protector -fno-pic -O1 -Wall -Wextra -Wno-unused-parameter \
  -I "$D/patch" -c "$D/scripts/ft_compile_smoke.c" -o /tmp/ft_smoke.o 2>&1
rc=$?
echo "COMPILE_EXIT=$rc"
if [ $rc -eq 0 ]; then
  aarch64-linux-gnu-ld -static -e _start -o /tmp/ft_smoke.elf /tmp/ft_smoke.o 2>&1
  echo "LINK_EXIT=$?"
  file /tmp/ft_smoke.elf /tmp/ft_smoke.o 2>/dev/null
  aarch64-linux-gnu-size /tmp/ft_smoke.elf 2>/dev/null
fi
echo
echo '=== uprobe offset verification (computed vs patched table) ==='
python3 - "$D/patch/ftrace_probe_section.h" <<'PY'
import re, subprocess, sys, json
hdr = open(sys.argv[1]).read()
real = {
 '/usr/system/lib/ld-musl-aarch64.so.1': '/var/tmp/w10sys/system/lib/ld-musl-aarch64.so.1',
 '/usr/system/lib64/libEGL.so': '/var/tmp/w10sys/system/lib64/libEGL.so',
 '/usr/vendor/lib64/passthrough/libmaleoon_v300.so': '/var/tmp/w10mnt-vendor/lib64/passthrough/libmaleoon_v300.so',
}
symmap = { 'ft_ioctl':'ioctl','ft_openat':'openat','ft_open':'open','ft_mmap':'mmap',
           'ft_write':'write','ft_syscall':'syscall',
           'ft_egl_init':'eglInitialize','ft_egl_create':'eglCreateContext',
           'ft_egl_makecur':'eglMakeCurrent','ft_egl_swap':'eglSwapBuffers',
           'ft_mal_egl_init':'eglInitialize','ft_mal_egl_create':'eglCreateContext',
           'ft_mal_vk_neg':'vk_icdNegotiateLoaderICDInterfaceVersion' }
def segs(path):
    out=subprocess.run(['readelf','-lW',path],capture_output=True,text=True).stdout
    r=[]
    for m in re.finditer(r'LOAD\s+0x([0-9a-f]+)\s+0x([0-9a-f]+)\s+0x[0-9a-f]+\s+0x([0-9a-f]+)',out):
        off,va,sz=int(m.group(1),16),int(m.group(2),16),int(m.group(3),16)
        r.append((va,off,sz))
    return r
def syms(path):
    out=subprocess.run(['readelf','--dyn-syms','-W',path],capture_output=True,text=True).stdout
    d={}
    for ln in out.splitlines():
        p=ln.split()
        if len(p)>=8 and p[3]=='FUNC' and p[6]!='UND':
            try: v=int(p[1],16)
            except ValueError: continue
            d.setdefault(p[7].split('@')[0],v)
    return d
bad=0; rows=[]
for line in hdr.splitlines():
    m=re.match(r'\s*\{\s*"(ft_[a-z_]+)",\s*"([^"]+)",\s*(0x[0-9a-fA-F]+)UL',line)
    if not m: continue
    ev, path, off = m.group(1),m.group(2),int(m.group(3),16)
    if path not in real:
        rows.append((ev,path,off,'NO_REAL_PATH')); bad+=1; continue
    rp=real[path]; ss=segs(rp); ds=syms(rp)
    v=ds.get(symmap.get(ev,''))
    if v is None:
        rows.append((ev,path,off,'SYMBOL_MISSING')); bad+=1; continue
    calc=None
    for va,fo,sz in ss:
        if va<=v<va+sz: calc=v-va+fo; break
    ok = (calc==off)
    rows.append((ev,path,off,'OK' if ok else f'MISMATCH(calc=0x{calc:x})'))
    if not ok: bad+=1
for r in rows: print(f'  {r[0]:18s} {r[1]}:0x{r[2]:x} {r[3]}')
print('BAD =', bad)
PY
} > "$EV/02-compile-smoke.txt" 2>&1
echo "wrote $EV/02-compile-smoke.txt"
sed -n '1,20p' "$EV/02-compile-smoke.txt"
