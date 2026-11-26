#!/usr/bin/env python3
"""
analyze_render_syscalls.py — 解析 librtrace.so 产出的 render-syscall.log。

典型用途：
  1) 实机复位后从 /cache/h7-bringup/render-syscall.log 拉回日志；
  2) 过滤出 render_service 的记录（默认 --comm render_service）；
  3) 查看“复位前最后 N 条事件”、最后窗口内事件、设备 open/ioctl 汇总；
  4) 输出候选 panic 触发点（Kirin/H7 专属设备节点、DRM/GPU/DMA 类 ioctl）。

用法：
  python3 analyze_render_syscalls.py render-syscall.log                         # 默认最后 200 条
  python3 analyze_render_syscalls.py render-syscall.log --last 500 --window-ms 2000
  python3 analyze_render_syscalls.py render-syscall.log --pid 512 --out report.md
  python3 analyze_render_syscalls.py render-syscall.log --json summary.json
  python3 analyze_render_syscalls.py --self-test

日志行格式（librtrace.so 输出，键值对以空格分隔，值可含空格）：
  t=<monotonic_ms> p=<pid> T=<tid> C=<comm> F=<func> ...key=value... [r=<ret>] [e=<errno>]
  F ∈ L(loaded) open/openat/open64/openat64/__open_2/__openat_2 ioctl mmap mprotect
      stat/lstat/fstat/fstatat/newfstatat/statx access/faccessat dup/dup3
      syscall-openat（libc syscall() 直调）
"""

import argparse
import collections
import json
import re
import sys

# ---------------------------------------------------------------- parsing ----

# 已知字段（用于按 " key=" 边界切分；P 值可能含空格）
KNOWN_KEYS = {
    "t", "p", "T", "C", "F", "P", "fl", "md", "r", "e", "fd", "dfd",
    "req", "dir", "ty", "nr", "sz", "arg", "len", "prot", "off", "addr",
    "a", "b", "mode",
}
_MARK = re.compile(r" ([A-Za-z_][A-Za-z0-9_]*)=")

NUMERIC_KEYS = {"t", "p", "T", "fl", "md", "r", "e", "fd", "dfd", "req",
                "dir", "ty", "nr", "sz", "arg", "len", "prot", "off", "addr",
                "a", "b", "mode"}
HEX_KEYS = {"fl", "md", "req", "arg", "len", "prot", "off", "addr", "mode", "r"}


def _to_int(key, value):
    v = value.strip()
    if not v:
        return None
    try:
        if key in HEX_KEYS and re.fullmatch(r"0x[0-9a-fA-F]+", v):
            return int(v, 16)
        if key == "r":
            # r 可能是十进制负数或 0x...；其它数值字段统一按十进制/0x 解析
            if re.fullmatch(r"-?\d+", v):
                return int(v)
        return int(v, 0)
    except (ValueError, TypeError):
        return None


def parse_line(line):
    """把一行 key=value 日志解析成 dict；非法行返回 None。"""
    line = line.rstrip("\n")
    if not line or not line.startswith("t="):
        return None
    marks = [(m.start(), m.group(1)) for m in _MARK.finditer(line)]
    fields = {"t": line[2:marks[0][0]] if marks else line[2:]}
    bounds = [(-1, None)] + marks
    for i, (pos, key) in enumerate(bounds):
        if key is None:
            continue
        start = pos + 1
        end = bounds[i + 1][0] if i + 1 < len(bounds) else len(line)
        seg = line[start:end]
        eq = seg.find("=")
        if eq < 0:
            continue
        fields[key] = seg[eq + 1:]
    out = {"raw": line}
    for k, v in fields.items():
        if k in NUMERIC_KEYS:
            n = _to_int(k, v)
            if n is not None:
                out[k] = n
                continue
        out[k] = v
    # 便捷字段
    f = out.get("F", "")
    if f in ("open", "openat", "open64", "openat64", "__open_2", "__openat_2",
             "syscall-openat"):
        out["kind"] = "open"
    elif f == "ioctl":
        out["kind"] = "ioctl"
    elif f == "mmap":
        out["kind"] = "mmap"
    elif f == "mprotect":
        out["kind"] = "mprotect"
    elif f.startswith(("stat", "lstat", "fstat", "newfstatat")):
        out["kind"] = "stat"
    elif f.startswith("access") or f.startswith("faccess"):
        out["kind"] = "access"
    elif f == "L":
        out["kind"] = "loaded"
    elif f in ("dup", "dup3"):
        out["kind"] = "dup"
    else:
        out["kind"] = "other"
    return out


def load_log(path, comm_filter=None, pid_filter=None):
    recs = []
    bad = 0
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        for line in fh:
            if not line.strip():
                continue
            rec = parse_line(line)
            if rec is None:
                bad += 1
                continue
            if comm_filter:
                comm = rec.get("C", "")
                if not any(tok in comm for tok in comm_filter):
                    continue
            if pid_filter and rec.get("p") not in pid_filter:
                continue
            recs.append(rec)
    return recs, bad


# ------------------------------------------------------------- formatting ----

def fmt_call(rec):
    """一行事件的可读摘要（用于“最后 N 条”表格）。"""
    k = rec.get("kind")
    F = rec.get("F", "?")
    if k == "open":
        det = "P=%s fl=%s" % (rec.get("P", "?"), hex(rec.get("fl", 0)))
        if rec.get("md") is not None:
            det += " md=%s" % hex(rec["md"])
        det += " r=%s" % rec.get("r", "?")
        if "e" in rec:
            det += " e=%s" % rec["e"]
        return "%s %s" % (F, det)
    if k == "ioctl":
        det = "fd=%s req=0x%x" % (rec.get("fd", -1), rec.get("req", 0) & 0xFFFFFFFFFFFFFFFF)
        det += " (dir=%s ty=0x%x nr=%s sz=%s)" % (
            rec.get("dir", "?"), rec.get("ty", 0), rec.get("nr", "?"), rec.get("sz", "?"))
        det += " arg=0x%x" % (rec.get("arg", 0, ) & 0xFFFFFFFFFFFFFFFF)
        if "P" in rec:
            det += " P=%s" % rec["P"]
        det += " r=%s" % rec.get("r", "?")
        if "e" in rec:
            det += " e=%s" % rec["e"]
        return "ioctl %s" % det
    if k == "mmap":
        det = "fd=%s len=0x%x prot=0x%x fl=0x%x off=0x%x P=%s r=%s" % (
            rec.get("fd", -1), rec.get("len", 0), rec.get("prot", 0),
            rec.get("fl", 0), rec.get("off", 0), rec.get("P", "?"),
            hex(rec["r"]) if rec.get("r", 0) >= 0 else rec.get("r"))
        if "e" in rec:
            det += " e=%s" % rec["e"]
        return "mmap %s" % det
    if k == "mprotect":
        det = "addr=0x%x len=0x%x prot=0x%x r=%s" % (
            rec.get("addr", 0), rec.get("len", 0), rec.get("prot", 0), rec.get("r", "?"))
        if "e" in rec:
            det += " e=%s" % rec["e"]
        return "mprotect %s" % det
    if k == "stat":
        det = ("P=%s" % rec["P"]) if "P" in rec else ("fd=%s P=%s" % (rec.get("fd", "?"), rec.get("P", "?")))
        det += " fl=0x%x r=%s" % (rec.get("fl", 0), rec.get("r", "?"))
        if "e" in rec:
            det += " e=%s" % rec["e"]
        return "%s %s" % (F, det)
    if k == "access":
        det = "P=%s mode=0x%x r=%s" % (rec.get("P", "?"), rec.get("mode", 0), rec.get("r", "?"))
        if "e" in rec:
            det += " e=%s" % rec["e"]
        return "%s %s" % (F, det)
    if k == "loaded":
        return "L(loaded) comm=%s cmd=%s" % (rec.get("comm", rec.get("C", "?")), rec.get("cmd", "?"))
    return "%s %s" % (F, rec.get("raw", ""))


DEV_PREFIXES = (
    "/dev/mali", "/dev/dri", "/dev/kgsl", "/dev/dma_heap", "/dev/ion",
    "/dev/dpu", "/dev/composer", "/dev/binder", "/dev/hdf", "/dev/display",
    "/dev/gpu", "/dev/panel", "/dev/fb", "/dev/teeperf",
)
HOT_HINTS = ("mali", "dri", "kgsl", "dma_heap", "ion", "dpu", "composer",
             "binder", "display", "gpu", "panel", "fb")


def is_device_path(p):
    return p.startswith("/dev/") or p.startswith("/proc/driver/") or p.startswith("/sys/class/")


def is_hot_path(p):
    return any(h in p for h in HOT_HINTS)


# -------------------------------------------------------------- reporting ----

def build_summary(recs, bad_lines, path):
    tvals = [r["t"] for r in recs if "t" in r]
    procs = collections.Counter((r.get("p"), r.get("C", "?")) for r in recs)
    kinds = collections.Counter(r.get("kind", "?") for r in recs)
    return {
        "log": path,
        "records": len(recs),
        "bad_lines": bad_lines,
        "t_min": min(tvals) if tvals else None,
        "t_max": max(tvals) if tvals else None,
        "duration_ms": (max(tvals) - min(tvals)) if tvals else None,
        "procs": [{"pid": p, "comm": c, "records": n} for (p, c), n in procs.most_common(10)],
        "kinds": dict(kinds),
    }


def print_event_table(recs, limit, title):
    print("\n## %s（共 %d 条，显示 %d 条）\n" % (title, len(recs), min(limit, len(recs))))
    if not recs:
        print("_（无记录）_")
        return
    sel = recs[-limit:]
    t_last = recs[-1].get("t", 0)
    print("| t_rel(ms) | pid/tid | F | 调用摘要 |")
    print("|---:|---|---|---|")
    for r in sel:
        t_rel = r.get("t", 0) - t_last
        print("| %d | %s/%s | %s | %s |" % (
            t_rel, r.get("p", "?"), r.get("T", "?"), r.get("F", "?"),
            fmt_call(r).replace("|", "\\|")))


def print_ioctl_summary(recs):
    print("\n## ioctl 汇总（按 fd 路径 + request 归并）\n")
    groups = collections.OrderedDict()
    for r in recs:
        if r.get("kind") != "ioctl":
            continue
        key = (r.get("P", "?"), r.get("req", 0), r.get("ty", 0), r.get("nr", 0), r.get("sz", 0))
        g = groups.setdefault(key, {"count": 0, "first": r.get("t"), "last": r.get("t"),
                                    "last_ret": None, "last_errno": None, "dirs": set()})
        g["count"] += 1
        g["last"] = r.get("t")
        g["last_ret"] = r.get("r")
        g["last_errno"] = r.get("e")
        g["dirs"].add(r.get("dir"))
    if not groups:
        print("_（无 ioctl 记录）_")
        return
    print("| fd path | req | dir | type | nr | size | 次数 | 首次t | 最后t | 最后结果 |")
    print("|---|---:|---:|---:|---:|---:|---:|---:|---:|---|")
    order = sorted(groups.items(), key=lambda kv: kv[1]["last"] or 0, reverse=True)
    for (p, req, ty, nr, sz), g in order[:60]:
        res = "r=%s" % g["last_ret"]
        if g["last_errno"] is not None:
            res += " e=%s" % g["last_errno"]
        print("| %s | 0x%x | %s | 0x%x | %s | %s | %d | %s | %s | %s |" % (
            p, req, ",".join(str(d) for d in g["dirs"]), ty, nr, sz,
            g["count"], g["first"], g["last"], res))


def print_device_summary(recs):
    opens = collections.Counter()
    info = {}
    for r in recs:
        if r.get("kind") == "open":
            p = r.get("P", "?")
            if is_device_path(p):
                opens[p] += 1
                info[p] = r
    print("\n## 设备节点 open 汇总\n")
    if not opens:
        print("_（无 /dev、/sys/class、/proc/driver 打开记录）_")
        return
    print("| path | 次数 | 最后 flags | 最后结果 |")
    print("|---|---:|---|---|")
    for p, n in opens.most_common(40):
        r = info[p]
        res = "r=%s" % r.get("r")
        if "e" in r:
            res += " e=%s" % r["e"]
        print("| %s | %d | 0x%x | %s |" % (p, n, r.get("fl", 0), res))


def print_suspects(recs, window_ms):
    print("\n## 复位前候选触发点（自动摘要）\n")
    if not recs:
        print("_（无记录）_")
        return
    t_last = recs[-1].get("t", 0)
    win = [r for r in recs if (t_last - r.get("t", 0)) <= window_ms]
    print("判据：日志最后一条事件 t=%d，窗口 = 最后 %d ms（%d 条记录）。\n" % (t_last, window_ms, len(win)))

    last_open = next((r for r in reversed(recs) if r.get("kind") == "open"), None)
    if last_open:
        print("- **最后一次 open**：`%s`（t=%d, flags=0x%x r=%s）" % (
            last_open.get("P"), last_open.get("t"), last_open.get("fl", 0), last_open.get("r")))
    last_ioctl = next((r for r in reversed(recs) if r.get("kind") == "ioctl"), None)
    if last_ioctl:
        print("- **最后一次 ioctl**：fd=%s path=%s req=0x%x (ty=0x%x nr=%s sz=%s) r=%s e=%s" % (
            last_ioctl.get("fd"), last_ioctl.get("P"), last_ioctl.get("req", 0),
            last_ioctl.get("ty", 0), last_ioctl.get("nr"), last_ioctl.get("sz"),
            last_ioctl.get("r"), last_ioctl.get("e", "-")))
    last_mmap = next((r for r in reversed(recs) if r.get("kind") == "mmap"), None)
    if last_mmap:
        print("- **最后一次 mmap**：fd=%s P=%s len=0x%x prot=0x%x r=%s" % (
            last_mmap.get("fd"), last_mmap.get("P"), last_mmap.get("len", 0),
            last_mmap.get("prot", 0), last_mmap.get("r")))

    dev_win = [r for r in win if is_device_path(r.get("P", "")) or
               (r.get("kind") == "ioctl" and is_device_path(r.get("P", "")))]
    hits = [r for r in dev_win if is_hot_path(r.get("P", ""))]
    if hits:
        print("\n**最后窗口内的设备/GPU/DRM/DMA 相关调用（%d 条，全部列出）**\n" % len(hits))
        print("| t | F | 摘要 |")
        print("|---:|---|---|")
        for r in hits[-50:]:
            print("| %d | %s | %s |" % (r.get("t"), r.get("F"),
                                        fmt_call(r).replace("|", "\\|")))
    else:
        print("\n- 最后窗口内没有命中 GPU/DRM/DMA/BINDER 关键字的设备调用；请直接看“最后 N 条事件”与 ioctl 汇总。")

    # ioctl by hot device with ret/errno distribution
    hot_io = collections.Counter()
    for r in recs:
        if r.get("kind") == "ioctl" and is_hot_path(r.get("P", "")):
            hot_io[(r.get("P"), r.get("req", 0), r.get("ty", 0), r.get("nr", 0))] += 1
    if hot_io:
        print("\n**GPU/DRM/DMA/BINDER 设备上的 ioctl 分布（Top 20）**\n")
        print("| path | req | type | nr | 次数 |")
        print("|---|---:|---:|---:|---:|")
        for (p, req, ty, nr), n in hot_io.most_common(20):
            print("| %s | 0x%x | 0x%x | %s | %d |" % (p, req, ty, nr, n))

    # 时间空档提示
    if len(recs) >= 2:
        gaps = [(recs[i].get("t", 0) - recs[i - 1].get("t", 0), i)
                for i in range(1, len(recs))]
        g, idx = max(gaps)
        if g > 500:
            print("\n- 最大事件空档：%d ms（在 t=%s 之前，前一条: %s）" % (
                g, recs[idx].get("t"), fmt_call(recs[idx - 1])))
    print("\n**下一步**：把“最后 N 条事件”和 ioctl 汇总贴给 Lead；优先对照 "
          "`/dev/mali0`、`/dev/dri/*`、`/dev/dma_heap/*`、`/dev/dpu*`、`/dev/kgsl-3d0` "
          "上的 ioctl（Kirin 专属 / 跨平台不匹配的 ioctl 最可能触发内核 panic）。")


def print_report(summary, recs, args):
    print("# render_service syscall probe 分析报告\n")
    print("- 日志：`%s`" % summary["log"])
    print("- 记录数：%d（非法行 %d）" % (summary["records"], summary["bad_lines"]))
    if summary["t_min"] is not None:
        print("- 时间范围：t=%d → %d ms（跨度 %d ms）" % (
            summary["t_min"], summary["t_max"], summary["duration_ms"]))
    print("- 进程分布（Top10）：")
    for p in summary["procs"]:
        print("    - pid=%s comm=%s records=%d" % (p["pid"], p["comm"], p["records"]))
    print("- 调用类型计数：%s" % ", ".join("%s=%d" % kv for kv in
                                          sorted(summary["kinds"].items(), key=lambda kv: -kv[1])))
    t_last = summary["t_max"]
    if t_last is not None:
        win = [r for r in recs if (t_last - r.get("t", 0)) <= args.window_ms]
    else:
        win = []
    print_event_table(win if args.show_window_only else recs, args.last,
                      "最后 %d 条事件" % args.last if not args.show_window_only
                      else "最后 %d ms 窗口内事件" % args.window_ms)
    if not args.show_window_only and args.window_ms:
        print_event_table(win, len(win), "最后 %d ms 窗口内全部事件" % args.window_ms)
    print_ioctl_summary(recs)
    print_device_summary(recs)
    print_suspects(recs, args.window_ms)


# ---------------------------------------------------------------- selftest ----

SELFTEST_LINES = [
    't=1000 p=100 T=101 C=render_service F=L comm=render_service cmd=/system/bin/render_service enabled=1 rate=200 fsync_ms=300 fp=@0xabc',
    't=1001 p=100 T=101 C=render_service F=access P=/dev/mali0 mode=0x0 r=0',
    't=1002 p=100 T=101 C=render_service F=open P=/dev/mali0 fl=0x80002 r=3',
    't=1003 p=100 T=101 C=render_service F=ioctl fd=3 req=0xc0406400 dir=3 ty=0x64 nr=0 sz=64 arg=0x7ff r=0 P=/dev/mali0',
    't=1004 p=100 T=102 C=render_service F=open P=/dev/dma_heap/system fl=0x80000 r=4',
    't=1005 p=100 T=102 C=render_service F=mmap len=0x1000 prot=0x3 fl=0x2 fd=4 off=0x0 P=/dev/dma_heap/system r=0x7f0000',
    't=1006 p=100 T=102 C=render_service F=ioctl fd=4 req=0x40086402 dir=1 ty=0x64 nr=2 sz=8 arg=0x7ff r=-25 e=25 P=/dev/dma_heap/system',
    't=1007 p=100 T=102 C=render_service F=open P=/system/etc/graphic/graphic_config.xml fl=0x0 r=5',
    't=1008 p=100 T=101 C=render_service F=fstat fd=5 P=/system/etc/graphic/graphic_config.xml fl=0x1000 r=0',
    't=1009 p=100 T=101 C=render_service F=openat dfd=-100 P=/dev/fb0 fl=0x0 r=6',
    't=1010 p=100 T=101 C=render_service F=ioctl fd=6 req=0x4600 dir=1 ty=0x46 nr=0 sz=0 arg=0x1 r=-1 e=1 P=/dev/fb0',
    'x=bad line that should be ignored',
]


def selftest():
    recs = []
    bad = 0
    for ln in SELFTEST_LINES:
        r = parse_line(ln)
        if r is None:
            bad += 1
        else:
            recs.append(r)
    assert bad == 1, "bad-line detection failed: %d" % bad
    assert recs[0]["kind"] == "loaded"
    assert recs[2]["P"] == "/dev/mali0" and recs[2]["fl"] == 0x80002, recs[2]
    io = [r for r in recs if r["kind"] == "ioctl"]
    assert len(io) == 3, len(io)
    assert io[0]["req"] == 0xC0406400 and io[0]["ty"] == 0x64 and io[0]["sz"] == 64
    assert io[2]["r"] == -1 and io[2]["e"] == 1
    mm = [r for r in recs if r["kind"] == "mmap"]
    assert mm and mm[0]["prot"] == 0x3 and mm[0]["P"] == "/dev/dma_heap/system"
    # fd/dfd 标签
    st = [r for r in recs if r["kind"] == "stat"]
    assert st and st[0]["F"] == "fstat" and st[0]["fd"] == 5, st
    # ioctl 汇总冒烟
    import io as _io
    buf = _io.StringIO()
    old = sys.stdout
    sys.stdout = buf
    try:
        print_ioctl_summary(recs)
        print_device_summary(recs)
        print_suspects(recs, 1000)
    finally:
        sys.stdout = old
    text = buf.getvalue()
    assert "/dev/mali0" in text and "c0406400" in text.lower()
    print("SELFTEST: PASS (%d records parsed, %d bad)" % (len(recs), bad))


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("log", nargs="?", help="render-syscall.log 路径")
    ap.add_argument("--comm", default="render_service",
                    help="按 C=comm 子串过滤（逗号分隔多个；默认 render_service；传 * 表示不过滤）")
    ap.add_argument("--pid", default="", help="按 pid 过滤（逗号分隔）")
    ap.add_argument("--last", type=int, default=200, help="显示最后 N 条事件（默认 200）")
    ap.add_argument("--window-ms", type=int, default=2000,
                    help="最后窗口毫秒数（默认 2000）")
    ap.add_argument("--show-window-only", action="store_true",
                    help="事件表只显示最后窗口内的记录")
    ap.add_argument("--out", help="同时写入 markdown 报告文件")
    ap.add_argument("--json", help="输出 JSON 摘要文件")
    ap.add_argument("--self-test", action="store_true", help="运行内置解析自检")
    args = ap.parse_args()

    if args.self_test:
        selftest()
        return 0
    if not args.log:
        ap.error("需要日志路径（或用 --self-test）")

    comm_filter = None if args.comm.strip() == "*" else [c for c in args.comm.split(",") if c]
    pid_filter = {int(x) for x in args.pid.split(",") if x.strip()} if args.pid else None
    recs, bad = load_log(args.log, comm_filter, pid_filter)
    if not recs:
        print("ERROR: 过滤后没有记录（comm 过滤=%s, pid 过滤=%s），请检查日志内容/格式。"
              % (comm_filter, pid_filter), file=sys.stderr)
        return 2
    summary = build_summary(recs, bad, args.log)
    if args.out:
        old = sys.stdout
        with open(args.out, "w", encoding="utf-8") as fh:
            sys.stdout = fh
            try:
                print_report(summary, recs, args)
            finally:
                sys.stdout = old
        print("report written: %s（%d records）" % (args.out, len(recs)))
    else:
        print_report(summary, recs, args)
    if args.json:
        with open(args.json, "w", encoding="utf-8") as fh:
            json.dump(summary, fh, ensure_ascii=False, indent=2)
        print("json written: %s" % args.json)
    return 0


if __name__ == "__main__":
    sys.exit(main())
