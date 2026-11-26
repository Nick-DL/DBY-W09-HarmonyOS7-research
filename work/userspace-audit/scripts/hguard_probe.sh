#!/bin/bash
set -u
K=/var/tmp/matepad11-kernel4-reference
C=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config
E=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
O=$D/evidence/init-re
echo "=== kernel source: hguard / reboot_wdt / kick ==="
grep -rln 'hguard\|reboot_wdt' "$K/drivers" "$K/kernel" "$K/fs" --include='*.c' --include='*.h' --include='Kconfig*' 2>/dev/null | head -20
echo "--- details"
grep -rn 'hguard\|user_list\|kick,' "$K/drivers" "$K/kernel" --include='*.c' --include='*.h' 2>/dev/null | head -30
echo
echo "=== config: HGUARD/REBOOT_WDT/QCOM_WATCHDOG ==="
grep -inE 'HGUARD|REBOOT_WDT|QCOM_WATCHDOG|WATCHDOG_V2|MSM_WATCHDOG' "$C"
echo
echo "=== init strings: autorun/module paths ==="
strings -a -n 5 "$E/system/bin/init" | grep -iE 'autorun|init_module|/system/lib64/init|load module|ModuleMgr|signal.*watchdog|hguard' | head -30
echo
echo "=== find xref in libkickdog to 'kick,init' and '/proc/sys/hguard/user_list' ==="
python3 - "$E/system/lib64/init/autorun/libkickdog.z.so" <<'EOF'
import sys, re, subprocess
elf=sys.argv[1]
out=subprocess.run(["readelf","-SW",elf],capture_output=True,text=True).stdout
secs=[]
for line in out.splitlines():
    m=re.match(r"\s*\[\s*\d+\]\s+(\S+)\s+(\S+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)\s+([0-9a-fA-F]+)",line)
    if m and m.group(2)!="NOBITS":
        secs.append((m.group(1),int(m.group(3),16),int(m.group(4),16),int(m.group(5),16)))
data=open(elf,"rb").read()
def vaddr_of(off):
    for n,a,o,s in secs:
        if o<=off<o+s: return a+(off-o)
    return None
# find target string file offsets
targets={}
for name in ("/proc/sys/hguard/user_list","kick,init","Kickdog: OpenInitWatchdogFile","Kickdog: KickInitdog start"):
    idx=data.find(name.encode())
    if idx>=0:
        targets[name]=(idx, vaddr_of(idx))
print("targets:",{k:hex(v) if v else None for k,(i,v) in targets.items()})
dis=subprocess.run(["llvm-objdump","-d","--no-show-raw-insn",elf],capture_output=True,text=True).stdout.splitlines()
insns=[]
for line in dis:
    m=re.match(r"\s*([0-9a-f]+):\s+(.*)$",line)
    if m: insns.append((int(m.group(1),16),m.group(2).strip()))
def find_xrefs(target):
    res=[]; adrp={}
    for i,(a,t) in enumerate(insns):
        m=re.match(r"adrp\s+x(\d+), 0x([0-9a-f]+)$",t)
        if m: adrp[m.group(1)]=int(m.group(2),16); continue
        m=re.match(r"add\s+x(\d+), x(\d+), #0x([0-9a-f]+)$",t)
        if m and m.group(2) in adrp and i-adrp[m.group(1)] if False else False: pass
        if m and m.group(2) in adrp:
            if adrp[m.group(2)]+int(m.group(3),16)==target:
                res.append(i)
    return res
for name,(off,va) in targets.items():
    if va is None: continue
    xr=find_xrefs(va)
    print(f"\n=== {name} @0x{va:x} xrefs={len(xr)}")
    for i in xr[:3]:
        for j in range(max(0,i-14), min(len(insns), i+8)):
            print(f"   {insns[j][0]:06x}: {insns[j][1]}")
EOF
