#!/bin/bash
set -u
S=/var/tmp/w10sys/system
LIBPATH="$S/lib64:$S/lib:$S/lib64/ndk:$S/lib64/chipset-sdk-sp:$S/lib64/platformsdk:$S/lib64/chipset-sdk:$S/lib64/chipset-pub-sdk"
cd /tmp
cat > ctortest.c <<'EOF'
typedef long long i64;
static inline i64 sys3(i64 n, i64 a, i64 b, i64 c)
{
    register i64 x8 asm("x8") = n;
    register i64 x0 asm("x0") = a;
    register i64 x1 asm("x1") = b;
    register i64 x2 asm("x2") = c;
    asm volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2) : "memory");
    return x0;
}
__attribute__((constructor)) static void ctor(void)
{
    const char *m = "[ctortest] constructor ran\n";
    sys3(64, 2, (i64)m, 27);
    i64 fd = sys3(56, -100, (i64)"/tmp/ctortest.log", 02001 /*O_WRONLY|O_APPEND*/ | 0100 /*O_CREAT*/);
    if (fd >= 0) sys3(64, fd, (i64)"[ctortest] log write ok\n", 24);
}
int probe_symbol_anchor(void) { return 0; }
EOF
clang --target=aarch64-linux-gnu -O2 -fPIC -shared -nostdlib -fuse-ld=lld -fno-builtin -fno-stack-protector \
  -fno-asynchronous-unwind-tables -fno-unwind-tables -o ctortest.so ctortest.c
echo "built ctortest.so: $(stat -c %s ctortest.so) bytes"
readelf -d ctortest.so | grep -E 'NEEDED|INIT_ARRAY' | sed 's/^/  /'
rm -f /tmp/ctortest.log
echo "=== run param under qemu with ctortest preload ==="
timeout 5 qemu-aarch64 -L "$S" -E LD_LIBRARY_PATH="$LIBPATH" -E LD_PRELOAD=/tmp/ctortest.so "$S/bin/param" 2>&1 | grep -aE 'ctortest|constructor' | head -5
echo "--- /tmp/ctortest.log ---"
[ -f /tmp/ctortest.log ] && cat /tmp/ctortest.log || echo "NO LOG"
echo
echo "=== strace: does loader call init_array of preload? (look for write(2) after mmap) ==="
timeout 5 qemu-aarch64 -strace -L "$S" -E LD_LIBRARY_PATH="$LIBPATH" -E LD_PRELOAD=/tmp/ctortest.so "$S/bin/param" 2>/dev/null | grep -aE 'ctortest|write\(2' | head -5
