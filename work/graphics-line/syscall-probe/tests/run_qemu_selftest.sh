#!/bin/bash
# tests/run_qemu_selftest.sh — offline functional test of librtrace.so:
#  1) build the probe (../build_probe.sh)
#  2) build a tiny aarch64 *dynamic* test payload that links H7's musl libc and
#     goes through musl's normal crt path (__libc_start_main) so LD_PRELOAD ctors run,
#     then calls libc open/ioctl/access/stat/mmap/mprotect/syscall
#  3) run it under qemu-aarch64 with LD_PRELOAD=librtrace.so and verify the log
#
# Requires (WSL): qemu-aarch64, clang/lld, donor system mounted at /var/tmp/w10sys.
set -u
cd "$(dirname "$0")/.."   # syscall-probe/
PROBE=$PWD
S=/var/tmp/w10sys/system
LIBPATH="$S/lib64:$S/lib:$S/lib64/ndk:$S/lib64/chipset-sdk-sp:$S/lib64/platformsdk:$S/lib64/chipset-sdk:$S/lib64/chipset-pub-sdk"

echo "=== 1) build probe ==="
bash build_probe.sh > /tmp/rt_build.log 2>&1 || { cat /tmp/rt_build.log; exit 1; }
grep -E 'built:|OK: no DT_NEEDED|OK: no undefined' /tmp/rt_build.log

echo
echo "=== 2) build aarch64 dynamic test payload (H7 musl libc, crt path) ==="
cat > /tmp/rt_payload.c <<'EOF'
typedef unsigned long u64;
extern int open(const char *, int, ...);
extern int ioctl(int, int, ...);
extern int access(const char *, int);
extern int stat(const char *, void *);
extern void *mmap(void *, unsigned long, int, int, int, long);
extern int mprotect(void *, unsigned long, int);
extern long write(int, const void *, unsigned long);
extern long syscall(long, ...);
extern int __libc_start_main(int (*main)(int, char **), int argc, char **argv,
                             void (*init)(void), void (*fini)(void),
                             void (*rtld_fini)(void), void *stack_end);

static char buf[512];

__attribute__((used)) int payload_main(int argc, char **argv)
{
    (void)argc; (void)argv;
    write(2, "[rt_payload] start\n", 19);
    int fd = open("/dev/null", 0);
    ioctl(fd, 0xdeadbeef, 0);                 /* invalid request -> ENOTTY, but logged */
    ioctl(fd, 0xc0406400, buf);               /* fake DRM-style request */
    access("/dev/null", 0);
    stat("/dev/null", buf);
    void *p = mmap((void *)0, 4096, 3, 0x22, -1, 0);
    mprotect(p, 4096, 1);
    syscall(29 /*ioctl*/, fd, 0x12345678, 0); /* libc syscall() direct path */
    syscall(56 /*openat*/, -100, (long)"/dev/null", 0, 0);
    write(2, "[rt_payload] done\n", 18);
    return 0;
}

__asm__(
    ".global _start\n"
    "_start:\n"
    "  mov x6, sp\n"           /* stack_end */
    "  ldr x1, [sp]\n"         /* argc */
    "  add x2, sp, #8\n"       /* argv */
    "  adr x0, payload_main\n"
    "  mov x3, #0\n"
    "  mov x4, #0\n"
    "  mov x5, #0\n"
    "  bl __libc_start_main\n"
    "  mov x0, #127\n"
    "  mov x8, #94\n"
    "  svc #0\n");
EOF
clang --target=aarch64-linux-gnu -O2 -nostdlib -fuse-ld=lld -fno-builtin -fno-stack-protector \
    -Wl,-dynamic-linker,/lib/ld-musl-aarch64.so.1 -Wl,--build-id=none \
    -o /tmp/render_service_iotest /tmp/rt_payload.c "$S/lib64/libc.so" || exit 1
echo "payload built: /tmp/render_service_iotest"
readelf -d /tmp/render_service_iotest | grep -E 'NEEDED' | sed 's/^/  /'

echo
echo "=== 3) run under qemu with LD_PRELOAD ==="
rm -f /tmp/render-syscall.log
timeout 20 qemu-aarch64 -L "$S" -E LD_LIBRARY_PATH="$LIBPATH" -E LD_PRELOAD="$PROBE/librtrace.so" \
    /tmp/render_service_iotest > /tmp/rt_payload.out 2>&1
echo "qemu exit: $?"
sed -n '1,3p' /tmp/rt_payload.out
echo
echo "=== 4) probe log checks ==="
LOG=/tmp/render-syscall.log
if [ ! -f "$LOG" ]; then echo "FAIL: no log file"; exit 2; fi
echo "log lines: $(wc -l < "$LOG")"
grep -a 'F=L' "$LOG" | head -2
echo "--- ioctl lines (expect 3: 0xdeadbeef / 0xc0406400 / syscall-0x12345678) ---"
grep -a 'F=ioctl' "$LOG" | head -8
echo "--- open /dev/null ---"
grep -aE 'F=(open|openat|syscall-openat).*P=/dev/null' "$LOG" | head -3
echo "--- mmap/mprotect ---"
grep -aE 'F=(mmap|mprotect)' "$LOG" | head -5
echo "--- verdict ---"
ok=1
grep -aq 'F=ioctl fd=[0-9]* req=0xdeadbeef' "$LOG" || { echo "MISS deadbeef"; ok=0; }
grep -aq 'F=ioctl fd=[0-9]* req=0xc0406400' "$LOG" || { echo "MISS c0406400"; ok=0; }
grep -aq 'req=0x12345678' "$LOG" || { echo "MISS syscall(29) path"; ok=0; }
grep -aq 'P=/dev/null' "$LOG" || { echo "MISS /dev/null open"; ok=0; }
grep -aq 'F=mmap' "$LOG" || { echo "MISS mmap"; ok=0; }
[ "$ok" = 1 ] && echo "SELFTEST: PASS" || { echo "SELFTEST: FAIL"; exit 3; }
