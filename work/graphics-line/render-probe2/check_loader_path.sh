#!/bin/bash
# check_loader_path.sh — H7 musl 库搜索路径与 render_service NEEDED 可解析性
set -u
S=/var/tmp/w10sys/system
V=/var/tmp/w10mnt-vendor
C=/var/tmp/w10mnt-chip_prod
P=/var/tmp/w10mnt-sys_prod
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/render-probe2
EX=$OUT/evidence
mkdir -p "$EX"

echo "=== ld-musl path file 查找 ===" | tee "$EX/loader-path.txt"
find /var/tmp/w10sys /var/tmp/w10mnt-vendor /var/tmp/w10mnt-chip_prod /var/tmp/w10mnt-sys_prod -maxdepth 4 -name 'ld-musl*' 2>/dev/null | head -20 | tee -a "$EX/loader-path.txt"
for f in /var/tmp/w10sys/etc/ld-musl-aarch64.path "$S/etc/ld-musl-aarch64.path" "$S/lib/ld-musl-aarch64.path"; do
  [ -f "$f" ] && { echo "== $f"; cat "$f"; echo; }
done | tee -a "$EX/loader-path.txt"

echo
echo "=== launcher LD_LIBRARY_PATH（v87/v88/v89 源码）===" | tee "$EX/launcher-env.txt"
for f in /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/h7_preinit_v87.c \
         /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/h7_preinit_v88.c \
         /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/h7_preinit_v89.c; do
  echo "-- $(basename "$f")"
  grep -nE 'LD_LIBRARY_PATH|LD_PRELOAD|RTRACE' "$f" | head -20
done | tee -a "$EX/launcher-env.txt"

echo
echo "=== 递归 NEEDED 可解析性（按 launcher 的 LD_LIBRARY_PATH + standard dirs）===" | tee "$EX/needed-resolve.txt"
python3 - "$S" "$V" "$C" "$P" <<'PY' | tee -a "$EX/needed-resolve.txt"
import os, subprocess, sys, collections
S,V,C,P = sys.argv[1:5]
dirs = [
    S+"/lib64", S+"/lib64/platformsdk", S+"/lib64/chipset-sdk-sp", S+"/lib64/chipset-sdk",
    S+"/lib64/chipset-pub-sdk", S+"/lib64/ndk", S+"/lib64/graphics3d", S+"/lib",
    V+"/lib64", V+"/lib64/chipsetsdk", V+"/lib64/passthrough", V+"/lib64/hw",
    C+"/lib64", P+"/lib64",
]
launcher_paths = [S+"/lib64", S+"/lib64/platformsdk", V+"/lib64"]
index = collections.defaultdict(list)
for d in dirs:
    if os.path.isdir(d):
        for f in os.listdir(d):
            if ".so" in f:
                index[f].append(os.path.join(d, f))
# also deep walk system/lib64 for subdirs
for dirpath, _dd, ff in os.walk(S+"/lib64"):
    for f in ff:
        if ".so" in f and f not in index:
            index[f].append(os.path.join(dirpath, f))

def needed(path):
    try:
        out = subprocess.run(["readelf","-dW",path],capture_output=True,text=True,timeout=20).stdout
    except Exception:
        return []
    return [m.group(1) for m in __import__("re").finditer(r"\(NEEDED\)\s+Shared library: \[([^\]]+)\]", out)]

start = S+"/bin/render_service"
# BFS over NEEDED; report for each lib whether resolvable via launcher LD_LIBRARY_PATH
seen=set(); missing=[]; resolved=collections.Counter()
q=[start]; depth={start:0}
while q:
    p=q.pop(0)
    if p in seen: continue
    seen.add(p)
    for n in needed(p):
        cands=[c for c in index.get(n,[])]
        ok_lp = [c for c in cands if any(c.startswith(d+"/") for d in launcher_paths)]
        if not cands:
            missing.append((n, p, "NOT FOUND IN IMAGE"))
        elif not ok_lp:
            missing.append((n, p, "only at " + ",".join(cands[:2])))
        else:
            resolved[n]+=1
        if cands:
            # follow first candidate only for BFS
            if cands[0] not in seen:
                q.append(cands[0])
print(f"launcher LD_LIBRARY_PATH dirs: {launcher_paths}")
print(f"libs reachable/analyzed: {len(seen)}")
print(f"NEEDED entries resolvable via launcher path: {len(resolved)} distinct")
print("")
print("!! NEEDED 不在 launcher LD_LIBRARY_PATH 中（exec 时 loader 找不到 -> 直接失败）:")
for n, owner, why in missing:
    print(f"  {n:45s} needed-by={os.path.basename(owner):35s} {why}")
print("")
print("(H7 正常启动由 init 负责设置服务 env；手工 launcher 只设了上面的 3 个目录)")
PY

echo
echo "=== H7 init 服务 env / LD_LIBRARY_PATH 配置检查 ===" | tee "$EX/h7-init-env.txt"
grep -rha 'LD_LIBRARY_PATH' "$S/etc" "$V/etc" "$S/etc/param" "$V/etc/param" 2>/dev/null | head -20 | tee -a "$EX/h7-init-env.txt"
echo "-- ld-musl path file 内容（若存在，是 loader 的默认搜索路径来源）--" | tee -a "$EX/h7-init-env.txt"
cat "$S/etc/ld-musl-aarch64.path" 2>/dev/null | tee -a "$EX/h7-init-env.txt"
cat "$S/lib/ld-musl-aarch64.path" 2>/dev/null | tee -a "$EX/h7-init-env.txt"
echo
ls -la "$S/etc/ld-musl-aarch64.path" "$S/lib/ld-musl-aarch64.path" 2>/dev/null
