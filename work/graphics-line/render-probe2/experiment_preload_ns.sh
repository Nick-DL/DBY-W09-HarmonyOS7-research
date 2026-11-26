#!/bin/bash
# experiment_preload_ns.sh — 用 H7 musl loader + namespace ini 在 qemu 下验证：
#   A) LD_PRELOAD=/rdtrace.so（根目录，不在 namespace 路径内）是否被拒
#   B) LD_PRELOAD=/system/lib64/librtrace.so（在 systemscence 默认路径内）是否生效
# 说明：qemu-user 会把 guest 绝对路径加上 QEMU_LD_PREFIX；我们构造一个 root，
#   /etc 为真实目录（放 namespace ini + ld-musl path），/system、/vendor 为指向供体的符号链接。
set -u
S=/var/tmp/w10sys/system
V=/var/tmp/w10mnt-vendor
PROBE=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/syscall-probe/librtrace.so
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/render-probe2
EX=$OUT/evidence
mkdir -p "$EX"
R=/tmp/rtns
LIBPATH="$S/lib64:$S/lib:$S/lib64/ndk:$S/lib64/chipset-sdk-sp:$S/lib64/platformsdk:$S/lib64/chipset-sdk:$S/lib64/chipset-pub-sdk"

echo "=== 构造 qemu root with real /etc + namespace ini ==="
rm -rf "$R"; mkdir -p "$R/etc" "$R/system" "$R/lib"
ln -sfn "$S" "$R/system_link_tmp" 2>/dev/null || true
rm -f "$R/system_link_tmp"
# /system 是真实目录：内含 bin/lib64/lib/... 的符号链接，便于 qemu 路径映射
mkdir -p "$R/system"
for n in bin lib64 lib etc usr vendor chip_prod sys_prod cust; do
  ln -sfn "$S/$n" "$R/system/$n" 2>/dev/null || true
done
rm -f "$R/system/etc"; ln -sfn "$S/etc" "$R/system/etc"
ln -sfn "$S/lib" "$R/lib_link_tmp" 2>/dev/null || true
rm -f "$R/lib_link_tmp" "$R/lib"; ln -sfn "$R/system/lib" "$R/lib"
# /vendor /chip_prod 等
ln -sfn "$V" "$R/vendor"
[ -d /var/tmp/w10mnt-chip_prod ] && ln -sfn /var/tmp/w10mnt-chip_prod "$R/chip_prod"
[ -d /var/tmp/w10mnt-sys_prod ] && ln -sfn /var/tmp/w10mnt-sys_prod "$R/sys_prod"
# /etc 真实目录：复制 namespace ini 系列 + ld-musl path
cp -a "$S"/etc/ld-musl-namespace-aarch64*.ini "$R/etc/" 2>/dev/null || true
cp -a "$S/../etc/ld-musl-aarch64.path" "$R/etc/" 2>/dev/null || true  # fallback
cp -a "$S/etc/ld-musl-aarch64.path" "$R/etc/" 2>/dev/null || true
# 探针副本：A) 根 /rdtrace.so   B) /system/lib64/librtrace.so（通过真实目录，避免覆盖只读挂载）
cp -a "$PROBE" "$R/rdtrace.so"
mkdir -p "$R/system/lib64" 2>/dev/null || true
# /system/lib64 是真实目录：把供体 lib64 其余内容以符号链接暴露，再加探针文件
if [ ! -d "$R/system/lib64" ] || [ -L "$R/system/lib64" ]; then rm -rf "$R/system/lib64"; mkdir -p "$R/system/lib64"; fi
for f in "$S"/lib64/*; do ln -sfn "$f" "$R/system/lib64/$(basename "$f")" 2>/dev/null || true; done
for f in "$S"/lib64/*/.; do :; done
# 子目录也链接
for d in "$S"/lib64/*/; do ln -sfn "$d" "$R/system/lib64/$(basename "$d")" 2>/dev/null || true; done
cp -a "$PROBE" "$R/system/lib64/librtrace.so"
# 把 /etc 里指向 /system 的绝对符号链接（如果有）保持；确认 loader path 文件真实存在
ls -la "$R/etc" | head -10

echo
echo "=== A) LD_PRELOAD=/rdtrace.so ===" | tee "$EX/preload-ns-experiment.txt"
rm -f /tmp/render-syscall.log
timeout 12 qemu-aarch64 -L "$R" -E LD_LIBRARY_PATH="$LIBPATH" -E LD_PRELOAD=/rdtrace.so \
    -E RTRACE_DEBUG=1 "$R/system/bin/render_service" > /tmp/rtA.out 2>&1
echo "qemu exit=$? ; stderr grep:" | tee -a "$EX/preload-ns-experiment.txt"
grep -aE 'Error|preload|librtrace|namespace|accessible|not permitted|Can.t' /tmp/rtA.out | head -10 | tee -a "$EX/preload-ns-experiment.txt"
if [ -f /tmp/render-syscall.log ]; then echo "probe log lines: $(wc -l < /tmp/render-syscall.log)"; head -2 /tmp/render-syscall.log; else echo "NO PROBE LOG"; fi | tee -a "$EX/preload-ns-experiment.txt"

echo
echo "=== B) LD_PRELOAD=/system/lib64/librtrace.so ===" | tee -a "$EX/preload-ns-experiment.txt"
rm -f /tmp/render-syscall.log
timeout 12 qemu-aarch64 -L "$R" -E LD_LIBRARY_PATH="$LIBPATH" -E LD_PRELOAD=/system/lib64/librtrace.so \
    -E RTRACE_DEBUG=1 "$R/system/bin/render_service" > /tmp/rtB.out 2>&1
echo "qemu exit=$? ; stderr grep:" | tee -a "$EX/preload-ns-experiment.txt"
grep -aE 'Error|preload|librtrace|namespace|accessible|not permitted|Can.t' /tmp/rtB.out | head -10 | tee -a "$EX/preload-ns-experiment.txt"
if [ -f /tmp/render-syscall.log ]; then echo "probe log lines: $(wc -l < /tmp/render-syscall.log)"; head -2 /tmp/render-syscall.log; else echo "NO PROBE LOG"; fi | tee -a "$EX/preload-ns-experiment.txt"

echo
echo "=== C) loader 是否读取 namespace ini（strace 检查）===" | tee -a "$EX/preload-ns-experiment.txt"
timeout 6 qemu-aarch64 -strace -L "$R" -E LD_LIBRARY_PATH="$LIBPATH" -E LD_PRELOAD=/rdtrace.so \
    "$R/system/bin/render_service" 2>&1 | grep -aE 'ld-musl|namespace|rdtrace' | head -15 | tee -a "$EX/preload-ns-experiment.txt"
