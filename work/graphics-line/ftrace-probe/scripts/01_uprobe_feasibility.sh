#!/bin/bash
# task-24 recon2: uprobe feasibility details (paths/offsets/fetch types/render linkage).
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
OUT=$P/work/graphics-line/ftrace-probe
EV=$OUT/evidence
SYS=/var/tmp/w10sys/system
VEN=/var/tmp/w10mnt-vendor
SRC=/var/tmp/matepad11-kernel4-h7src
{
echo '=== 1) render_service linkage (dynamic vs static) ==='
readelf -h "$SYS/bin/render_service" | grep -E 'Type|Machine'
readelf -d "$SYS/bin/render_service" 2>/dev/null | grep -c NEEDED
readelf -d "$SYS/bin/render_service" 2>/dev/null | grep NEEDED | sed 's/.*\[//;s/\]//' | tr '\n' ' '; echo
echo
echo '=== 2) H7 libc symlink target & segments ==='
ls -la "$SYS/lib64/libc.so" "$SYS/lib64/ld-musl-aarch64.so.1" 2>/dev/null
readlink -f "$SYS/lib64/libc.so"
readelf -lW "$SYS/lib64/libc.so" 2>/dev/null | awk '/LOAD/{print $2,$3,$5}' | head -5
echo
echo '=== 3) file offsets for uprobe targets (st_value -> file offset via PT_LOAD) ==='
python3 - <<'PY'
import re, subprocess, sys
libs = {
 'libc': '/var/tmp/w10sys/system/lib64/libc.so',
 'libEGL': '/var/tmp/w10sys/system/lib64/libEGL.so',
 'libmaleoon': '/var/tmp/w10mnt-vendor/lib64/passthrough/libmaleoon_v300.so',
}
syms = {
 'libc': ['open','openat','ioctl','mmap','write','syscall','read','close'],
 'libEGL': ['eglInitialize','eglCreateContext','eglMakeCurrent','eglSwapBuffers'],
 'libmaleoon': ['eglInitialize','eglCreateContext','vk_icdNegotiateLoaderICDInterfaceVersion'],
}
for name, path in libs.items():
    print(f'--- {name}: {path}')
    try:
        seg = subprocess.run(['readelf','-lW',path], capture_output=True, text=True).stdout
        loads=[]
        for m in re.finditer(r'LOAD\s+0x([0-9a-f]+)\s+0x([0-9a-f]+)\s+0x[0-9a-f]+\s+0x([0-9a-f]+)\s+0x([0-9a-f]+)', seg):
            off,vaddr,paddr,filesz = int(m.group(1),16),int(m.group(2),16),int(m.group(3),16),int(m.group(4),16)
            loads.append((vaddr,off,filesz))
        ds = subprocess.run(['readelf','--dyn-syms','-W',path], capture_output=True, text=True).stdout
        vals={}
        for ln in ds.splitlines():
            parts=ln.split()
            if len(parts)>=8 and parts[3]=='FUNC':
                try: val=int(parts[1],16)
                except ValueError: continue
                nm=parts[7].split('@')[0]
                vals.setdefault(nm,val)
        for s in syms[name]:
            v=vals.get(s)
            if v is None:
                print(f'  {s}: MISSING dynsym'); continue
            fo=None
            for vaddr,off,filesz in loads:
                if vaddr<=v<vaddr+filesz:
                    fo = v - vaddr + off; break
            print(f'  {s}: vaddr=0x{v:x} file_off=0x{fo:x}' if fo is not None else f'  {s}: vaddr=0x{v:x} NO_SEGMENT')
    except Exception as e:
        print('  ERROR', e)
PY
echo
echo '=== 4) DBY 4.19 uprobe fetch types: ustring / user-memory support? ==='
grep -rn 'ustring\|USER_STRING\|user_string\|trace_uprobe' "$SRC/kernel/trace/trace_probe.c" "$SRC/kernel/trace/trace_uprobe.c" 2>/dev/null | head -30
echo '--- probe fetch type enum:'
grep -n 'FETCH_TYPE\|TPARG_FL_\|enum.*fetch' "$SRC/kernel/trace/trace_probe.h" 2>/dev/null | head -20
echo
echo '=== 5) preinit v88: H7 root/vendor/system mount paths (for uprobe registration paths) ==='
grep -nE 'mount_retry\("|/usr/vendor|/usr/system|/usr"|"erofs"' "$P/work/boot-image/h7/h7_preinit_v88.c" | head -40
echo
echo '=== 6) existing logger_child / kmsg capture in v88 (reuse pattern) ==='
sed -n '494,560p' "$P/work/boot-image/h7/h7_preinit_v88.c"
} > "$EV/01-uprobe-feasibility.txt" 2>&1
echo "wrote $EV/01-uprobe-feasibility.txt"
wc -l "$EV/01-uprobe-feasibility.txt"
