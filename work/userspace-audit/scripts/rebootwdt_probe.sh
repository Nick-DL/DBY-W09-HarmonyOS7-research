#!/bin/bash
set -u
K=/var/tmp/matepad11-kernel4-reference
E=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf
echo "=== hw_reboot_wdt.c summary ==="
F=$K/drivers/staging/android/hwlogger/hw_reboot_wdt.c
wc -l $F
grep -nE 'trace_rb|user_list|hguard|panic|reboot|kick|module_init|misc_register|proc_create|timer|timeout|cmdline' $F | head -60
echo
echo "=== hwlogger Kconfig / config ==="
grep -rn 'REBOOT_WDT\|HWLOGGER' $K/drivers/staging/android/hwlogger/Kconfig 2>/dev/null | head
grep -inE 'HWLOGGER|REBOOT_WDT' /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config | head
echo
echo "=== librebootmodule: annotated DoRebootPanic (search strings) ==="
python3 - "$E/system/lib64/init/reboot/librebootmodule.z.so" <<'PYEOF'
import sys,re,subprocess
elf=sys.argv[1]
out=subprocess.run(["readelf","-SW",elf],capture_output=True,text=True).stdout
secs=[]
for line in out.splitlines():
    m=re.match(r"\s*\[\s*\d+\]\s+(\S+)\s+(\S+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)",line)
    if m and m.group(2)!="NOBITS": secs.append((m.group(1),int(m.group(3),16),int(m.group(4),16),int(m.group(5),16)))
data=open(elf,"rb").read()
def va(off):
    for n,a,o,s in secs:
        if o<=off<o+s: return a+(off-o)
    return None
tgts={}
for name in ("Don't panic in resuce mode!","DoRebootPanic %s","panic caused by %s:","/proc/poweroff_reason"):
    i=data.find(name.encode())
    if i>=0: tgts[name]=va(i)
print({k:hex(v) if v else None for k,v in tgts.items()})
dis=subprocess.run(["llvm-objdump","-d","--no-show-raw-insn",elf],capture_output=True,text=True).stdout.splitlines()
insns=[]
for line in dis:
    m=re.match(r"\s*([0-9a-f]+):\s+(.*)$",line)
    if m: insns.append((int(m.group(1),16),m.group(2).strip()))
def xrefs(target):
    res=[];adrp={}
    for i,(a,t) in enumerate(insns):
        m=re.match(r"adrp\s+x(\d+), 0x([0-9a-f]+)$",t)
        if m: adrp[m.group(1)]=int(m.group(2),16);continue
        m=re.match(r"add\s+x(\d+), x(\d+), #0x([0-9a-f]+)$",t)
        if m and m.group(2) in adrp and adrp[m.group(2)]+int(m.group(3),16)==target:
            res.append(i)
    return res
for name,t in tgts.items():
    if not t: continue
    xr=xrefs(t)
    print(f"\n=== {name} @0x{t:x} xrefs={len(xr)}")
    for i in xr[:2]:
        for j in range(max(0,i-20),min(len(insns),i+6)):
            print(f"  {insns[j][0]:06x}: {insns[j][1]}")
PYEOF
