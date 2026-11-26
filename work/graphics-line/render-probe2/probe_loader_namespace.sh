#!/bin/bash
# probe_loader_namespace.sh — H7 musl loader 的 namespace/preload 策略取证
set -u
S=/var/tmp/w10sys/system
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/render-probe2
EX=$OUT/evidence
mkdir -p "$EX"
LD=$S/lib/ld-musl-aarch64.so.1

echo "=== namespace ini 文件内容 ===" | tee "$EX/loader-namespace.txt"
for f in "$S"/etc/ld-musl-namespace-*.ini "$S"/etc/ld-musl-namespace-aarch64.ini; do
  [ -f "$f" ] || continue
  { echo "===== $f ($(stat -c %s "$f") bytes)"; cat "$f"; echo; } | tee -a "$EX/loader-namespace.txt"
done

echo
echo "=== loader 版本/构建信息 ===" | tee -a "$EX/loader-namespace.txt"
strings -a -n 5 "$LD" | grep -iE 'musl|version|1\.[0-9]\.[0-9]|namespace|huawei|ohos|hmos' | head -40 | tee -a "$EX/loader-namespace.txt"
echo "-- loader 中 preload/secure 相关字符串 --" | tee -a "$EX/loader-namespace.txt"
strings -a -t x -n 4 "$LD" | grep -iE 'LD_PRELOAD|preload|AT_SECURE|secure|setuid|capab|namespace|permitted|whitelist|allowlist|trusted' | head -60 | tee -a "$EX/loader-namespace.txt"
echo "-- loader 导出符号 --" | tee -a "$EX/loader-namespace.txt"
readelf -sW --dyn-syms "$LD" 2>/dev/null | awk '$4=="FUNC" && $7!="UND" {print "  "$8}' | head -60 | tee -a "$EX/loader-namespace.txt"

echo
echo "=== 是否存在 preload 白名单/策略配置文件（全镜像）===" | tee "$EX/loader-policy-files.txt"
find /var/tmp/w10sys /var/tmp/w10mnt-vendor -maxdepth 5 \( -name '*preload*' -o -name '*namespace*' -o -name '*ld-musl*' \) 2>/dev/null | head -40 | tee -a "$EX/loader-policy-files.txt"
echo
echo "=== 检查 loader 是否读取 ini（strings 中的路径）===" | tee -a "$EX/loader-policy-files.txt"
strings -a -n 6 "$LD" | grep -E '^/|\.ini|\.path|/etc/' | head -40 | tee -a "$EX/loader-policy-files.txt"

echo
echo "=== ld-musl-aarch64.path 中是否包含 /rdtrace.so 所在目录（v87 用 / 根；v88 用 /system/lib64）===" | tee -a "$EX/loader-policy-files.txt"
echo "/ 根目录不在 path 文件里，但 LD_PRELOAD 绝对路径不经过搜索路径，理论上无需在 path 中" | tee -a "$EX/loader-policy-files.txt"
