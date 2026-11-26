#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
E=$D/elf
echo "=== DT_NEEDED of HDF/IPC binaries ==="
for f in system/bin/hdf_devmgr system/bin/samgr vendor/bin/hdf_devhost \
         system/lib64/chipset-sdk-sp/libhdf_host.z.so \
         system/lib64/chipset-sdk-sp/libhdf_ipc_adapter.z.so \
         system/lib64/chipset-sdk-sp/libhdf_utils.z.so \
         system/lib64/libhdf_platform.z.so \
         vendor/lib64/libdisplay_composer_driver_1.0.z.so \
         vendor/lib64/passthrough/indirect/libhdi_input.z.so; do
  echo "--- $f"
  readelf -d "$E/$f" 2>/dev/null | grep -E 'NEEDED|SONAME' | sed 's/^ *//'
done
echo
echo "=== libc version strings ==="
strings -a -n 8 "$E/system/lib/ld-musl-aarch64.so.1" | grep -iE 'musl|libc version|OpenHarmony|HarmonyOS|1\.[0-9]\.[0-9]' | head -15
echo
echo "=== libc faccessat2 fallback disasm (nr 439 site) ==="
llvm-objdump -d --no-show-raw-insn "$E/system/lib/ld-musl-aarch64.so.1" 2>/dev/null > /tmp/libc.dis
grep -nE 'mov\s+w8, #0x1b7|mov\s+w8, #439|#0x1b7' /tmp/libc.dis | head -5
LINE=$(grep -n 'mov.*w8, #0x1b7' /tmp/libc.dis | head -1 | cut -d: -f1)
if [ -n "${LINE:-}" ]; then sed -n "$((LINE-6)),$((LINE+18))p" /tmp/libc.dis; fi
echo
echo "=== init: vaddr->string for open() args near ioctl sites ==="
python3 - "$E/system/bin/init" <<'EOF'
import subprocess, re, sys
elf=sys.argv[1]
# program headers via readelf
out=subprocess.run(["readelf","-lW",elf],capture_output=True,text=True).stdout
segs=[]
for line in out.splitlines():
    m=re.match(r"\s*LOAD\s+0x([0-9a-f]+)\s+0x([0-9a-f]+)\s+0x[0-9a-f]+\s+0x([0-9a-f]+)\s+0x([0-9a-f]+)",line)
    if m:
        segs.append((int(m.group(1),16),int(m.group(2),16),int(m.group(3),16),int(m.group(4),16)))
data=open(elf,'rb').read()
def readstr(vaddr):
    for off,vaddr0,filesz,memsz in segs:
        if vaddr0<=vaddr<vaddr0+memsz:
            fo=off+(vaddr-vaddr0)
            end=data.find(b'\0',fo,fo+200)
            if end<0: return None
            try: return data[fo:end].decode('utf-8')
            except: return None
    return None
# parse disasm; for each bl open, backtrack adrp/add pairs
dis=subprocess.run(["llvm-objdump","-d","--no-show-raw-insn",elf],capture_output=True,text=True).stdout.splitlines()
insns=[]
for line in dis:
    m=re.match(r"\s*([0-9a-f]+):\s+(.*)$",line)
    if m: insns.append((int(m.group(1),16),m.group(2).strip()))
open_sites=[]
for i,(a,t) in enumerate(insns):
    if re.match(r"bl\s+.*<open(at)?@plt>$",t):
        # look back 8 for adrp/add pair to x0
        adrp=None; add=None
        for j in range(i-1,max(-1,i-10)-1,-1):
            a2,t2=insns[j]
            m=re.match(r"adrp\s+x(\d+), 0x([0-9a-f]+)$",t2)
            if m and add is None:
                adrp=(m.group(1),int(m.group(2),16))
            m=re.match(r"add\s+x(\d+), x(\d+), #0x([0-9a-f]+)$",t2)
            if m and adrp and m.group(1)==adrp[0]==m.group(2):
                add=int(m.group(3),16)
                s=readstr(adrp[1]+add)
                if s and ("/dev" in s or "/sys" in s or "/proc" in s or "/" in s):
                    open_sites.append((a,s))
                add=None
print(f"open sites with resolvable path strings: {len(open_sites)}")
for a,s in open_sites:
    print(f"  0x{a:x} -> {s!r}")
EOF
