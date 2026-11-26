#!/bin/bash
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/mini-init-design/scripts/toolchain-check.txt
exec > "$OUT" 2>&1
echo "=== compilers ==="
for c in clang clang-18 clang-17 aarch64-linux-gnu-gcc aarch64-linux-musl-gcc musl-gcc ld.lld lld; do
  printf '%-28s' "$c"; command -v "$c" 2>/dev/null || echo "(absent)"
done
echo
echo "=== clang version ==="
clang --version 2>/dev/null | head -3
echo
echo "=== sysroots / libc dirs ==="
ls -d /usr/aarch64-linux-gnu /usr/aarch64-linux-gnu/lib /usr/aarch64-linux-gnu/include 2>/dev/null
ls /usr/aarch64-linux-gnu/lib 2>/dev/null | head -10
ls /usr/lib/aarch64-linux-gnu 2>/dev/null | head -5
echo
echo "=== musl related packages ==="
dpkg -l 2>/dev/null | grep -iE 'musl|aarch64|libc6' | head -20
echo
echo "=== lld-link static test: can clang build aarch64 static with libc? ==="
cat > /tmp/t.c <<'EOF'
#include <stdio.h>
int main(void){ printf("ok\n"); return 0; }
EOF
clang --target=aarch64-linux-gnu -static -o /tmp/t_static /tmp/t.c 2>&1 | head -5
file /tmp/t_static 2>/dev/null
echo
echo "=== freestanding test (project pattern) ==="
cat > /tmp/t2.c <<'EOF'
typedef long i64;
static i64 sys3(long n, i64 a, i64 b, i64 c){
  register i64 x8 asm("x8")=n; register i64 x0 asm("x0")=a;
  register i64 x1 asm("x1")=b; register i64 x2 asm("x2")=c;
  asm volatile("svc #0":"+r"(x0):"r"(x8),"r"(x1),"r"(x2):"memory");
  return x0;
}
void _start(void){ sys3(64,1,(i64)"hi\n",3); sys3(93,0,0,0); }
EOF
clang -target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector -fno-builtin -fuse-ld=lld -Wl,-e,_start -o /tmp/t2_static /tmp/t2.c 2>&1 | head -5
file /tmp/t2_static 2>/dev/null
echo
echo "=== existing static helpers in work/ ==="
file /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/private_mount_exec /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/donor_toybox 2>/dev/null
echo
echo "=== can we run aarch64 binaries under qemu? ==="
command -v qemu-aarch64-static qemu-aarch64 2>/dev/null || echo "(no qemu user emulation)"
echo
echo "=== WSL arch ==="
uname -m
echo DONE
