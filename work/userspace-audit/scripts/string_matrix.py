#!/usr/bin/env python3
"""String-token matrix across donor ELF set: which kernel interfaces are referenced."""
import os, subprocess, json, re, sys

ELF_ROOT = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf"
OUT = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/string-token-matrix.json"
TOKENS = [
 "/dev/dri","/dev/kgsl","/dev/mali","/dev/ion","/dev/dma_heap","/dev/dma-buf","/dev/dma_reclaim",
 "/dev/fb","/dev/input","/dev/access_token","/dev/binder","/dev/hdf","/dev/dev_mgr","/dev/hwbinder",
 "dev_mgr","hdf_kevent","hdf_devhost","hyperhold","metacrypt","bbox","fsverity","fscrypt","hmfs",
 "hvb","io_uring","seccomp","clone3","openat2","fsopen","fspick","mount_setattr","pidfd",
 "memfd_secret","futex_waitv","epoll_pwait2","faccessat2","userfaultfd","rseq","dma-buf","dma_buf",
 "gralloc","drmMode","/dev/graphics","vulkan","kgsl","adreno","mali0",
 "ACCESS_TOKEN","access_token_id","tokenid","BINDER_FEATURE","get_tokenid","workingset","zram",
 "dm-verity","dm_verity","verity","syscall","hisysevent","ffrt","xpm","encaps","metacrypt",
]
res = {}
files = []
for root, dirs, fs in os.walk(ELF_ROOT):
    for f in fs:
        files.append(os.path.join(root, f))
for path in sorted(files):
    rel = os.path.relpath(path, ELF_ROOT)
    try:
        out = subprocess.run(["strings", "-a", "-n", "4", path], capture_output=True, text=True, errors="replace").stdout
    except Exception as e:
        res[rel] = {"error": str(e)}
        continue
    low = out.lower()
    hits = {}
    for t in TOKENS:
        idx = low.find(t.lower())
        if idx >= 0:
            # capture printable example containing token
            line_start = low.rfind("\n", 0, idx) + 1
            line_end = low.find("\n", idx)
            if line_end < 0: line_end = len(low)
            ex = out[line_start:line_end].strip()[:160]
            cnt = low.count(t.lower())
            hits[t] = {"count": cnt, "example": ex}
    res[rel] = hits
json.dump(res, open(OUT, "w"), indent=1)
# compact report
keys = set()
for h in res.values():
    keys.update(h.keys())
print("files:", len(res))
for t in TOKENS:
    fs = [f for f, h in res.items() if t in h]
    if fs:
        print(f"\n## {t}  ({len(fs)} files)")
        for f in fs[:12]:
            print(f"   {f}: {res[f][t]['example']}")
