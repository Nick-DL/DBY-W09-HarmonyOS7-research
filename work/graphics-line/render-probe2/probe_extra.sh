#!/bin/bash
# probe_extra.sh — 补充证据：symlink 解析、调用点、Mesa/软件 GL、ctor 顺序测试
set -u
S=/var/tmp/w10sys/system
V=/var/tmp/w10mnt-vendor
C=/var/tmp/w10mnt-chip_prod
P=/var/tmp/w10mnt-sys_prod
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/render-probe2
EX=$OUT/evidence

echo "=== 1) vendor chipsetsdk EGL/GLES impl symlinks ===" | tee "$EX/impl-symlinks.txt"
ls -la "$V/lib64/chipsetsdk" 2>/dev/null | grep -iE 'EGL|GLES|OpenCL' | tee -a "$EX/impl-symlinks.txt"
echo "-- 真实 impl 库 --" | tee -a "$EX/impl-symlinks.txt"
for p in "$V/lib64/passthrough"; do ls -la "$p" 2>/dev/null | grep -iE 'EGL|GLES|maleoon|hvgr|mali|OpenCL' | head -30; done | tee -a "$EX/impl-symlinks.txt"

echo
echo "=== 2) render_service 导入符号 & 关键调用点 ===" | tee "$EX/render-imports.txt"
{
  echo "-- render_service dynsym UND --"
  readelf -sW --dyn-syms "$S/bin/render_service" 2>/dev/null | awk '$7=="UND" && $8!="" {print "  "$8}' | grep -v '^  $' | sort -u | head -80
  echo "-- render_service 字符串 grep --"
  strings -a -n 5 "$S/bin/render_service" | grep -iE 'egl|vulkan|gpu|render|composer|thread|service|init' | head -60
} >> "$EX/render-imports.txt"

echo
echo "=== 3) 谁调用 EGL/Vulkan（reachable libs 里的字符串/符号）===" | tee "$EX/api-callers.txt"
{
  for d in "$S/lib64" "$S/lib64/platformsdk" "$S/lib64/chipset-sdk-sp" "$V/lib64"; do
    [ -d "$d" ] || continue
    for tok in 'eglGetDisplay' 'eglInitialize' 'eglCreateContext' 'vkCreateInstance' 'vkEnumeratePhysicalDevices' 'LoadVendorDriver' 'libEGL_mesa' 'libEGL_impl' 'GALLIUM_DRIVER' 'zink'; do
      hits=$(grep -rla --include='*.so' "$tok" "$d" 2>/dev/null | head -6 | tr '\n' ' ')
      [ -n "$hits" ] && echo "  $tok -> $hits"
    done
  done
} >> "$EX/api-callers.txt"

echo
echo "=== 4) libmaleoon_v300.so NEEDED/依赖 & libhvgr 查找 ===" | tee "$EX/maleoon.txt"
F=$V/lib64/passthrough/libmaleoon_v300.so
{
  ls -la "$F" 2>/dev/null
  readelf -dW "$F" 2>/dev/null | grep -E 'NEEDED|SONAME|INIT_ARRAYSZ' | head -30
  echo "-- strings: /dev, hvgr, mali, ioctl, sys/devices --"
  strings -a -n 5 "$F" 2>/dev/null | grep -iE '/dev/|hvgr|mali|kgsl|sys/devices|ioctl|ioctl_|drv' | head -60
  echo "-- 系统中 libhvgr* / libGLES_mali* / libEGL_impl 实际文件 --"
  find "$S" "$V" "$C" "$P" -maxdepth 4 \( -name 'libhvgr*' -o -name 'libGLES_mali*' -o -name 'libEGL_impl*' -o -name '*maleoon*' \) 2>/dev/null | head -30
} >> "$EX/maleoon.txt"

echo
echo "=== 5) Mesa 软件驱动真实性：libgallium 导出符号/驱动注册 ===" | tee "$EX/mesa-driver-verify.txt"
{
  G=$S/lib64/libgallium-25.0.1.so
  echo "-- libgallium NEEDED --"
  readelf -dW "$G" | grep -E 'NEEDED|SONAME|INIT_ARRAYSZ' | head -20
  echo "-- libgallium 中 swrast/llvmpipe 精确上下文 --"
  strings -a -t x -n 4 "$G" | grep -iE 'swrast|llvmpipe|softpipe|draw_|lp_|kms_swrast' | head -40
  echo "-- libgallium UND 里与 llvmpipe/LLVM 相关 --"
  readelf -sW --dyn-syms "$G" 2>/dev/null | awk '$7=="UND" && $8!=""{print "  "$8}' | grep -iE 'llvm|swrast|lp_|draw' | head -20
  echo "-- 是否存在 dri 驱动模块目录 --"
  find "$S" -type d \( -name dri -o -name 'targets' \) 2>/dev/null | head
  find "$S" -name '*_dri.so' 2>/dev/null | head
  echo "-- libEGL_mesa 使用者 --"
  grep -rla --include='*.so' 'libEGL_mesa' "$S" "$V" 2>/dev/null | head
} >> "$EX/mesa-driver-verify.txt"

echo
echo "=== 6) EGL 选择相关配置/参数 ===" | tee "$EX/egl-selection.txt"
{
  grep -rha -E 'libEGL_impl|libEGL_mesa|EGL_PLATFORM|ro\.hardware\.egl|mesa|zink' "$S/etc" "$V/etc" "$S/param" "$S/etc/param" 2>/dev/null | head -40
  find "$S" "$V" -maxdepth 4 -name 'egl.cfg' -o -name '*egl*json' -o -name '*graphic*json' 2>/dev/null | head -20
} >> "$EX/egl-selection.txt"

echo
echo "=== 7) musl ctor 顺序测试（preload vs NEEDED 库构造器）===" | tee "$EX/ctor-order.txt"
cd /tmp
cat > rtA.c <<'EOF'
typedef long long i64;
static inline i64 w(i64 fd, const char *s, i64 n){ register i64 x8 asm("x8")=64; register i64 x0 asm("x0")=fd; register i64 x1 asm("x1")=(i64)s; register i64 x2 asm("x2")=n; asm volatile("svc #0":"+r"(x0):"r"(x8),"r"(x1),"r"(x2):"memory"); return x0; }
__attribute__((constructor)) static void ca(void){ w(2, "[ctor-order] PRELOAD_A_preload_ctor\n", 36); }
int preload_marker(void){ return 1; }
EOF
cat > rtB.c <<'EOF'
typedef long long i64;
static inline i64 w(i64 fd, const char *s, i64 n){ register i64 x8 asm("x8")=64; register i64 x0 asm("x0")=fd; register i64 x1 asm("x1")=(i64)s; register i64 x2 asm("x2")=n; asm volatile("svc #0":"+r"(x0):"r"(x8),"r"(x1),"r"(x2):"memory"); return x0; }
__attribute__((constructor)) static void cb(void){ w(2, "[ctor-order] NEEDED_B_ctor\n", 28); }
int needed_marker(void){ return 2; }
EOF
cat > rtM.c <<'EOF'
typedef long long i64;
static inline i64 w(i64 fd, const char *s, i64 n){ register i64 x8 asm("x8")=64; register i64 x0 asm("x0")=fd; register i64 x1 asm("x1")=(i64)s; register i64 x2 asm("x2")=n; asm volatile("svc #0":"+r"(x0):"r"(x8),"r"(x1),"r"(x2):"memory"); return x0; }
extern int needed_marker(void);
extern int __libc_start_main(int (*main)(int,char**), int, char**, void*, void*, void*, void*);
__attribute__((used)) int app_main(int argc, char **argv){ (void)argc;(void)argv; int x=needed_marker(); w(2,"[ctor-order] MAIN\n",18); return x; }
__asm__(".global _start\n_start:\n mov x6, sp\n ldr x1,[sp]\n add x2, sp, #8\n adr x0, app_main\n mov x3,#0\n mov x4,#0\n mov x5,#0\n bl __libc_start_main\n mov x0,#127\n mov x8,#94\n svc #0\n");
EOF
clang --target=aarch64-linux-gnu -O2 -fPIC -shared -nostdlib -fuse-ld=lld -fno-builtin -fno-stack-protector \
  -fno-asynchronous-unwind-tables -o /tmp/rtA.so rtA.c 2>/dev/null
clang --target=aarch64-linux-gnu -O2 -fPIC -shared -nostdlib -fuse-ld=lld -fno-builtin -fno-stack-protector \
  -fno-asynchronous-unwind-tables -o /tmp/rtB.so rtB.c 2>/dev/null
clang --target=aarch64-linux-gnu -O2 -nostdlib -fuse-ld=lld -fno-builtin -fno-stack-protector \
  -fno-asynchronous-unwind-tables -Wl,-dynamic-linker,/lib/ld-musl-aarch64.so.1 -Wl,--build-id=none \
  -o /tmp/rtorder rtM.c /tmp/rtB.so "$S/lib64/libc.so" 2>/dev/null
LIBPATH="$S/lib64:$S/lib:$S/lib64/ndk:$S/lib64/chipset-sdk-sp:$S/lib64/platformsdk:$S/lib64/chipset-sdk:$S/lib64/chipset-pub-sdk"
echo "-- run order (H7 musl, LD_PRELOAD=/tmp/rtA.so) --" | tee -a "$EX/ctor-order.txt"
timeout 10 qemu-aarch64 -L "$S" -E LD_LIBRARY_PATH="$LIBPATH" -E LD_PRELOAD=/tmp/rtA.so /tmp/rtorder 2>&1 | grep -a 'ctor-order' | tee -a "$EX/ctor-order.txt"
echo
echo done
