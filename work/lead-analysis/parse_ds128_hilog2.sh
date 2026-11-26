#!/bin/bash
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/graphics-line-ds128
python3 - "$D/hilog.bin" <<'PY'
import sys
sys.path.insert(0, "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis")
from parse_hilog import parse, LEVELS
msgs = parse(sys.argv[1])
print("total:", len(msgs))
keys = ("Composer", "composer", "Display", "display", "EGL", "Exit", "exit", "stop",
        "Stop", "Shutdown", "shutdown", "XCollie", "RenderService", "RSRenderService",
        "InitRenderServer", "SetParameter", "bootevent", "fail", "Fail", "error", "Error",
        "Vulkan", "vulkan", "Mali", "maleoon", "hvgr", "GPU", "Gpu")
hits = []
for m in msgs:
    tag = m.get("tag", "")
    c = m.get("content", "")
    if any(k in tag or k in c for k in keys):
        hits.append(m)
print("hits:", len(hits))
print("=== LAST 120 hits ===")
for m in hits[-120:]:
    print(f"[{LEVELS.get(m['level'],'?')}] {m.get('tag','')}: {m.get('content','')[:170]}")
PY
