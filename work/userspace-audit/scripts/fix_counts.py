#!/usr/bin/env python3
import os
REP = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/research/h7-userspace-kernel-requirements.md"
doc = open(REP, encoding="utf-8").read()
pairs = [
 ("- 采样对象（67 个 ELF）：", "- 采样对象（67 个 ELF 纳入 syscall 扫描；`elf/` 目录另含 4 个仅供字符串证据的 `libdmabufheap`/`liballocator_*` 库，共 71 个）："),
 ("| `elf/` | 67 个提取的 H7 ELF（system/vendor/ramdisk），含 init、init_early、两套 libc、IPC/HDF/显示/输入/安全库 |",
  "| `elf/` | 71 个提取的 H7 ELF（system/vendor/ramdisk；其中 67 个纳入 syscall 扫描），含 init、init_early、两套 libc、IPC/HDF/显示/输入/安全库 |"),
]
changed = 0
for a, b in pairs:
    if a in doc:
        doc = doc.replace(a, b)
        changed += 1
    else:
        print("NOT FOUND:", a[:60])
open(REP, "w", encoding="utf-8").write(doc)
print("changed:", changed, "bytes:", os.path.getsize(REP))
