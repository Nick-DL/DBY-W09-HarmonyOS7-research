#!/usr/bin/env python3
"""Correction: H7 gallium contains swrast/softpipe, not llvmpipe (survey4 count)."""
import os

ROOT = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/vendor-transplant"
repls = {
    "notes.md": [
        ("含 `VK_DRIVER_ID_MESA_LLVMPIPE`、`DRI_SWRastLoader`、`SWRAST_NO_PRESENT`、大量 `ZINK:*` 字符串 → **llvmpipe/swrast 软件光栅 + Zink（GL on Vulkan）** 都在。",
         "含 `DRI_SWRastLoader`、`SWRAST_NO_PRESENT`、`VK_DRIVER_ID_MESA_LLVMPIPE`（enum 字符串）、大量 `ZINK:*` → **swrast/softpipe 软件光栅 + Zink（GL on Vulkan）**；注意 `software-fallback/data/h7-graphics-survey4.txt` 计数显示 **llvmpipe=0、swrast=1**（没有编入 llvmpipe，实际软件驱动用 **softpipe/swrast**，性能很低）。"),
        ("若需要 GPU 加速：启动 B2（Mesa/freedreno KGSL，musl）", "若需要 GPU 加速：启动 B2（Mesa/freedreno KGSL，musl）"),
        ("**B1（H7 Mesa 软件兜底 + 我们的 display VDI）：可行，先做**。",
         "**B1（H7 Mesa 软件兜底 + 我们的 display VDI）：可行，先做**（软件驱动为 softpipe/swrast，能画但很慢）。"),
    ],
    "library-inventory.md": [
        ("含 llvmpipe/swrast（`DRI_SWRastLoader`、`SWRAST_NO_PRESENT`、`VK_DRIVER_ID_MESA_LLVMPIPE`）与 Zink（GL-on-Vulkan）",
         "含 swrast/softpipe 软件光栅（`DRI_SWRastLoader`、`SWRAST_NO_PRESENT`；survey4 计数 llvmpipe=0/swrast=1）与 Zink（GL-on-Vulkan）"),
    ],
    "replacement-plan.md": [
        ("| `MESA_LOADER_DRIVER_OVERRIDE` | `swrast`（或 `llvmpipe`） | 强制 Mesa 软件驱动，避免 Mesa 探测 GPU 失败 |",
         "| `MESA_LOADER_DRIVER_OVERRIDE` | `swrast`（或 `softpipe`） | 强制 Mesa 软件驱动（H7 gallium 未编入 llvmpipe；用 swrast/softpipe） |"),
        ("| `GALLIUM_DRIVER` | `llvmpipe` | 明确 gallium 软光栅 |",
         "| `GALLIUM_DRIVER` | `softpipe`（或 `swrast`） | 明确 gallium 软光栅 |"),
    ],
    "device-validation.md": [
        ("`MESA_LOADER_DRIVER_OVERRIDE=swrast`、`GALLIUM_DRIVER=llvmpipe`、`MESA_DEBUG=1`、",
         "`MESA_LOADER_DRIVER_OVERRIDE=swrast`、`GALLIUM_DRIVER=softpipe`、`MESA_DEBUG=1`、"),
        ("Mesa 日志显示 driver = `llvmpipe`/`swrast`；",
         "Mesa 日志显示 driver = `softpipe`/`swrast`（H7 gallium 无 llvmpipe）；"),
        ("加 `EGL_PLATFORM=surfaceless`、`MESA_LOADER_DRIVER_OVERRIDE=swrast`；",
         "加 `EGL_PLATFORM=surfaceless`、`MESA_LOADER_DRIVER_OVERRIDE=swrast`、`GALLIUM_DRIVER=softpipe`；"),
    ],
}
for fname, pairs in repls.items():
    path = os.path.join(ROOT, fname)
    text = open(path, encoding="utf-8").read()
    for old, new in pairs:
        if old in text:
            text = text.replace(old, new)
        else:
            print("MISS", fname, old[:40])
    open(path, "w", encoding="utf-8").write(text)
    print("updated", fname)
