#!/usr/bin/env python3
import subprocess, re
p = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf/system/lib/ld-musl-aarch64.so.1"
out = subprocess.run(["llvm-objdump","-d","--no-show-raw-insn",p], capture_output=True, text=True, errors="replace")
print("rc=", out.returncode, "stdout len=", len(out.stdout), "stderr head=", out.stderr[:200])
lines = out.stdout.splitlines()
print("lines=", len(lines))
n_ins = 0; n_svc = 0; svc_samples=[]; mov_x8=0
for line in lines:
    m = re.match(r"\s*([0-9a-fA-F]+):\s+(.*)$", line)
    if m:
        n_ins += 1
        t = m.group(2).strip()
        if "svc" in t:
            n_svc += 1
            if len(svc_samples) < 3: svc_samples.append((m.group(1), repr(t)))
        if re.search(r"\bmov[z]?\s+(?:x|w)8,", t):
            mov_x8 += 1
print("ins=", n_ins, "svc=", n_svc, "mov_x8=", mov_x8)
print(svc_samples)
print("\n".join(lines[26540:26555]))
