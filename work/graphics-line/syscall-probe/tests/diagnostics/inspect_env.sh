#!/bin/bash
set -u
S=/var/tmp/w10sys
LED=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/lead-render-trace
echo "=== render_service file ==="
ls -la "$S/system/bin/render_service"
file "$S/system/bin/render_service" 2>/dev/null || true
echo "--- readelf -h -d -l (interp/needed) ---"
readelf -h "$S/system/bin/render_service" | grep -E 'Class|Machine|Type|Entry'
readelf -d "$S/system/bin/render_service" | grep -E 'NEEDED|SONAME|RPATH|RUNPATH|FLAGS' | head -20
readelf -l "$S/system/bin/render_service" | grep -E 'interpreter|INTERP' 
echo "--- symtab/uid bits ---"
stat -c '%A %U %G %s %n' "$S/system/bin/render_service"
ls -la "$S/system/bin/sa_main" 2>/dev/null
echo
echo "=== cfgs defining render_service ==="
grep -rln 'render_service' "$S/system/etc/init" 2>/dev/null | head -10
for f in $(grep -rln '"name" *: *"render_service"' "$S/system/etc/init" 2>/dev/null | head -3); do echo "--- $f"; cat "$f"; done
echo
echo "=== profile files ==="
ls -la "$S/system/profile/" 2>/dev/null | grep -i render | head
ls -la "$S/system/profile/render_service.json" 2>/dev/null
echo
echo "=== lead existing .so ==="
ls -la "$LED/librender_trace.so"
readelf -h "$LED/librender_trace.so" | grep -E 'Class|Machine|Type'
readelf -d "$LED/librender_trace.so" | grep -E 'NEEDED|SONAME|FLAGS' || echo "(no dynamic section deps)"
readelf -sW "$LED/librender_trace.so" | grep -E 'UND|openat|ioctl|mmap' | head -10
echo
echo "=== toolchain aarch64 test compile ==="
cd /tmp
cat > t.c <<'EOF'
typedef long i64;
static i64 sys0(long n){register i64 x8 asm("x8")=n;register i64 x0 asm("x0");asm volatile("svc #0":"+r"(x0):"r"(x8):"memory");return x0;}
i64 openat(i64 d,const char*p,i64 f,i64 m){return sys0(56);}
EOF
clang --target=aarch64-linux-gnu -nostdlib -fPIC -shared -fuse-ld=lld -O2 -o t.so t.c 2>&1 | head -5
file t.so 2>/dev/null | head -1
readelf -d t.so | grep -E 'NEEDED|TEXTREL' || echo "(no NEEDED - good)"
