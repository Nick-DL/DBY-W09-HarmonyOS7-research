#!/usr/bin/env python3
"""
needed_topology.py — R2 任务第 2 项：H7 render_service NEEDED 递归拓扑 + 最早硬件/驱动触点静态证据。

做法（全部离线、只读）：
  1) 在供体挂载点内建立 soname -> 路径 索引；
  2) 从 /system/bin/render_service 起 BFS 展开 NEEDED（记录 depth/chain、init_array 构造器数）；
  3) 对每个库扫描字符串：/dev/* 节点、dlopen 的 lib*.so、关键驱动 token
     （hvgr/mali/kgsl/drm/dma_heap/dpu/display/egl/vulkan/gralloc/LoadVendorDriver）；
  4) 输出：topology.txt（树 + 每库详情）、topology.csv（表）、devices_hits.txt（全库 /dev 命中）、
     driver_hits.txt（关键 token/符号命中）、ranking.txt（最早触点排序建议）。

用法：python3 needed_topology.py [--root /var/tmp/w10sys] [--max-depth 6]
"""
import argparse
import collections
import csv
import os
import re
import subprocess
import sys

SEARCH_ROOTS = [
    ("/var/tmp/w10sys/system/lib64", "system/lib64"),
    ("/var/tmp/w10sys/system/lib", "system/lib"),
    ("/var/tmp/w10sys/system/lib64/platformsdk", "system/lib64/platformsdk"),
    ("/var/tmp/w10sys/system/lib64/chipset-sdk-sp", "system/lib64/chipset-sdk-sp"),
    ("/var/tmp/w10sys/system/lib64/chipset-sdk", "system/lib64/chipset-sdk"),
    ("/var/tmp/w10sys/system/lib64/chipset-pub-sdk", "system/lib64/chipset-pub-sdk"),
    ("/var/tmp/w10sys/system/lib64/ndk", "system/lib64/ndk"),
    ("/var/tmp/w10mnt-vendor/lib64", "vendor/lib64"),
    ("/var/tmp/w10mnt-chip_prod/lib64", "chip_prod/lib64"),
    ("/var/tmp/w10mnt-sys_prod/lib64", "sys_prod/lib64"),
    ("/var/tmp/w10sys/system/lib64/modules", "system/lib64/modules"),
]

DEV_RE = re.compile(rb"/dev/[A-Za-z0-9_.+/-]+")
LIB_RE = re.compile(rb"(?:lib|lib64/)[A-Za-z0-9_.+-]+\.(?:z\.)?so\b")
TOKENS = [
    b"hvgr", b"mali", b"kgsl", b"drm", b"dma_heap", b"dma-buf", b"dpu",
    b"display", b"composer", b"gralloc", b"egl", b"vulkan", b"GLES",
    b"LoadVendorDriver", b"libEGL_impl", b"libhvgr", b"vendor", b"ion",
    b"hdi", b"vulkan", b"gpu", b"ddr", b"dvfs", b"ioctl",
]
# 与 H7 图形线最相关的优先 token
HOT = [b"hvgr", b"mali", b"kgsl", b"drm", b"dma_heap", b"dpu", b"composer",
       b"gralloc", b"libEGL_impl", b"LoadVendorDriver", b"display", b"vulkan"]


def readelf_dynamic(path):
    """返回 (needed 列表, init_array_size, soname)."""
    needed, init_sz, soname = [], 0, ""
    try:
        out = subprocess.run(["readelf", "-dW", path], capture_output=True, text=True,
                             timeout=20).stdout
    except Exception:
        return needed, init_sz, soname
    for line in out.splitlines():
        m = re.search(r"\(NEEDED\)\s+Shared library: \[([^\]]+)\]", line)
        if m:
            needed.append(m.group(1))
        m = re.search(r"\(INIT_ARRAYSZ\)\s+(\d+)", line)
        if m:
            init_sz = int(m.group(1))
        m = re.search(r"\(SONAME\)\s+Library soname: \[([^\]]+)\]", line)
        if m:
            soname = m.group(1)
    return needed, init_sz, soname


def find_interp(path):
    try:
        out = subprocess.run(["readelf", "-lW", path], capture_output=True, text=True,
                             timeout=20).stdout
        m = re.search(r"Requesting program interpreter: ([^\]]+)\]", out)
        return m.group(1) if m else ""
    except Exception:
        return ""


def scan_strings(path, max_bytes=40 * 1024 * 1024):
    """返回 (dev 列表, dlopen lib 列表, token 命中 dict, 关键符号列表)。"""
    try:
        data = open(path, "rb").read(max_bytes)
    except Exception:
        return [], [], {}, []
    devs = sorted(set(m.group(0).decode("latin1") for m in DEV_RE.finditer(data)))
    libs = sorted(set(m.group(0).decode("latin1") for m in LIB_RE.finditer(data)))
    tok_hits = collections.Counter()
    for t in TOKENS:
        tok_hits[t.decode()] = data.count(t)
    syms = []
    for s in (b"LoadVendorDriver", b"hvgr", b"EGL_", b"vkCreateInstance",
              b"vkGetInstanceProcAddr", b"Vulkan", b"Mali", b"KGSL"):
        if s in data:
            syms.append(s.decode("latin1"))
    return devs, libs, dict(tok_hits), syms


class Index:
    def __init__(self):
        self.by_name = collections.defaultdict(list)

    def build(self):
        for root, _label in SEARCH_ROOTS:
            if not os.path.isdir(root):
                continue
            for dirpath, _dirs, files in os.walk(root):
                for f in files:
                    if ".so" in f:
                        p = os.path.join(dirpath, f)
                        self.by_name[f].append(p)

    def resolve(self, soname, prefer_dirs=()):
        cands = self.by_name.get(soname, [])
        if not cands:
            return None
        for d in prefer_dirs:
            for c in cands:
                if d in c:
                    return c
        return sorted(cands, key=lambda p: (len(p), p))[0]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default="/var/tmp/w10sys")
    ap.add_argument("--max-depth", type=int, default=6)
    ap.add_argument("--out", default=".")
    ap.add_argument("--start", default="/var/tmp/w10sys/system/bin/render_service")
    args = ap.parse_args()

    idx = Index()
    idx.build()
    print(f"lib index: {sum(len(v) for v in idx.by_name.values())} files, "
          f"{len(idx.by_name)} distinct names")

    start = args.start
    needed0, _, _ = readelf_dynamic(start)
    interp = find_interp(start)
    print(f"start: {start}")
    print(f"  interp: {interp}")
    print(f"  NEEDED: {needed0}")

    # BFS
    info = {}       # path -> dict
    edges = collections.defaultdict(list)
    chain = {}
    order = []
    q = collections.deque()
    for n in needed0:
        q.append((n, 1, f"render_service -> {n}"))
    seen = set()
    while q:
        name, depth, ch = q.popleft()
        path = idx.resolve(name)
        if path is None:
            info.setdefault(name, {"path": None, "depth": depth, "chain": ch,
                                   "needed": [], "init_sz": 0, "devs": [], "libs": [],
                                   "tok": {}, "syms": []})
            continue
        if path in seen:
            continue
        seen.add(path)
        needed, init_sz, soname = readelf_dynamic(path)
        devs, libs, tok, syms = scan_strings(path)
        info[path] = {"path": path, "name": name, "depth": depth, "chain": ch,
                      "needed": needed, "init_sz": init_sz, "devs": devs,
                      "libs": libs, "tok": tok, "syms": syms, "soname": soname}
        order.append(path)
        if depth < args.max_depth:
            for nn in needed:
                q.append((nn, depth + 1, ch + f" -> {nn}"))

    # 输出 topology.txt
    lines = []
    lines.append(f"# render_service NEEDED topology (start={start}, interp={interp})")
    lines.append("")
    lines.append("## 顶层 NEEDED")
    for n in needed0:
        p = idx.resolve(n)
        lines.append(f"- {n}  ->  {p if p else 'MISSING'}")
    lines.append("")
    lines.append(f"## 递归展开（{len(order)} 个库，depth<= {args.max_depth}）")
    for path in order:
        d = info[path]
        lines.append(f"\n### depth={d['depth']} {d['name']}")
        lines.append(f"  path: {path}")
        lines.append(f"  soname: {d['soname']}")
        lines.append(f"  NEEDED({len(d['needed'])}): {', '.join(d['needed']) if d['needed'] else '-'}")
        lines.append(f"  init_array bytes: {d['init_sz']} ({'有构造器' if d['init_sz'] else '无构造器'})")
        if d["devs"]:
            lines.append(f"  /dev hits: {', '.join(d['devs'][:40])}")
        hot = {k: v for k, v in d["tok"].items() if k.encode() in HOT and v}
        if hot:
            lines.append(f"  HOT tokens: {hot}")
        if d["syms"]:
            lines.append(f"  symbols/strings: {d['syms']}")
        if d["libs"]:
            lines.append(f"  dlopen/lib refs: {', '.join(d['libs'][:30])}")
    topo_txt = "\n".join(lines) + "\n"
    open(os.path.join(args.out, "topology.txt"), "w", encoding="utf-8").write(topo_txt)
    print(topo_txt[:3000])

    # topology.csv
    csv_path = os.path.join(args.out, "topology.csv")
    with open(csv_path, "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["depth", "name", "path", "init_array_bytes", "needed_count",
                    "dev_hits", "hot_tokens", "dlopen_refs", "symbols"])
        for path in order:
            d = info[path]
            hot = ";".join(f"{k}:{v}" for k, v in d["tok"].items()
                           if k.encode() in HOT and v)
            w.writerow([d["depth"], d["name"], path, d["init_sz"],
                        len(d["needed"]), ";".join(d["devs"][:60]), hot,
                        ";".join(d["libs"][:40]), ";".join(d["syms"])])

    # devices_hits: 全库 /dev 命中（含非递归库：扫描索引内所有 lib 一次，成本大，限制在 BFS 内的库即可）
    dev_lines = ["# 每个已加载库的 /dev 字符串命中", ""]
    for path in order:
        d = info[path]
        if d["devs"]:
            dev_lines.append(f"{d['name']} ({path}) depth={d['depth']}")
            for dev in d["devs"]:
                dev_lines.append(f"    {dev}")
    open(os.path.join(args.out, "devices_hits.txt"), "w", encoding="utf-8").write(
        "\n".join(dev_lines) + "\n")

    # driver_hits: 关键 token / 全库精确定位（含文件偏移，便于反汇编）
    drv = ["# 关键驱动字符串/符号定位（文件偏移 hex）", ""]
    for token in [b"/dev/hvgr0", b"libEGL_impl", b"LoadVendorDriver",
                  b"libhvgr", b"/dev/mali", b"/dev/kgsl", b"/dev/dma_heap",
                  b"/dev/dri", b"swiftshader", b"lavapipe", b"llvmpipe", b"zink"]:
        drv.append(f"## token {token.decode('latin1')}")
        hits = 0
        for path in order:
            try:
                data = open(path, "rb").read()
            except Exception:
                continue
            for m in re.finditer(re.escape(token), data):
                if hits < 40:
                    drv.append(f"  {os.path.basename(path)}: off=0x{m.start():x} "
                               f"file={path}")
                hits += 1
        if hits == 0:
            drv.append("  (none)")
    open(os.path.join(args.out, "driver_hits.txt"), "w", encoding="utf-8").write(
        "\n".join(drv) + "\n")

    print(f"\nwrote topology.txt / topology.csv / devices_hits.txt / driver_hits.txt ({args.out})")


if __name__ == "__main__":
    sys.exit(main())
