#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
INIT=$D/work/userspace-audit/elf/system/bin/init
S=$D/work/userspace-audit/scripts
O=$D/work/lead-analysis/init-service-rootcause
{
echo "######## sandbox service attr parse 0x61480-0x61590"
llvm-objdump -d --no-show-raw-insn --start-address=0x61480 --stop-address=0x615a0 "$INIT" 2>/dev/null
echo "######## xref scan for sandbox strings"
python3 - <<'EOF'
import re, subprocess
elf="/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf/system/bin/init"
dis="/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/work-disasm/init.dis.txt"
secs=[]
out=subprocess.run(["readelf","-SW",elf],capture_output=True,text=True).stdout
for line in out.splitlines():
    m=re.match(r"\s*\[\s*\d+\]\s+(\S+)\s+(\S+)\s+([0-9a-f]+)\s+([0-9a-f]+)\s+([0-9a-f]+)",line)
    if m and m.group(2)!="NOBITS": secs.append((m.group(1),int(m.group(3),16),int(m.group(4),16),int(m.group(5),16)))
data=open(elf,"rb").read()
def va(off):
    for n,a,o,s in secs:
        if o<=off<o+s: return a+(off-o)
    return None
targets={}
for name in ("const.sandbox","Do make sandbox start","Enter system sandbox success","Enter chipset sandbox success","sandbox-root","Get sandbox root path out of memory","Parse sandbox cfg file is %s","Init sandbox with invalid arguments","using prelink list","Failed to get misc path","/dev/unix/socket/","mksandbox"):
    i=data.find(name.encode())
    targets[name]=va(i) if i>=0 else None
print({k:(hex(v) if v else None) for k,v in targets.items()})
insns=[]
for line in open(dis,encoding="utf-8",errors="replace"):
    m=re.match(r"\s*([0-9a-fA-F]+):\s+(.*)$",line)
    if m: insns.append((int(m.group(1),16),m.group(2).strip()))
def xrefs(t):
    res=[];adrp={}
    for i,(a,tt) in enumerate(insns):
        m=re.match(r"adrp\s+x(\d+), 0x([0-9a-f]+)$",tt)
        if m: adrp[m.group(1)]=int(m.group(2),16); continue
        m=re.match(r"add\s+x(\d+), x(\d+), #0x([0-9a-f]+)$",tt)
        if m and m.group(2) in adrp and adrp[m.group(2)]+int(m.group(3),16)==t:
            res.append(i)
    return res
for name,t in targets.items():
    if not t: continue
    xr=xrefs(t)
    print(f"\n=== {name} @0x{t:x} xrefs={len(xr)}")
    for i in xr[:3]:
        for j in range(max(0,i-10),min(len(insns),i+4)):
            print(f"   {insns[j][0]:08x}: {insns[j][1]}")
EOF
} > "$O/init-sandbox-probe.txt" 2>&1
wc -l "$O/init-sandbox-probe.txt"
cat "$O/init-sandbox-probe.txt"
