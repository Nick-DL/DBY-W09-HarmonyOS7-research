#!/bin/bash
set -u
E=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
W=/var/tmp/h7-abi-audit
O=$D/evidence/init-re
B=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
mkdir -p "$E/system/lib64/init/reboot" "$E/system/lib64/full"
if ! mountpoint -q "$W/mnt-system"; then mount -t erofs -o loop,ro "$B/system.img" "$W/mnt-system" 2>/dev/null; fi
cp -a "$W/mnt-system/system/lib64/init/reboot/." "$E/system/lib64/init/reboot/" 2>/dev/null
cp -a "$W/mnt-system/system/lib64/init/autorun/." "$E/system/lib64/init/autorun/" 2>/dev/null
echo "=== init/reboot files ==="
find "$E/system/lib64/init/reboot" "$E/system/lib64/init/autorun" -type f -printf '%s %p\n' 2>/dev/null
echo
echo "=== resolve init strings at key addresses ==="
python3 - "$E/system/bin/init" <<'EOF'
import sys,re,subprocess
elf=sys.argv[1]
out=subprocess.run(["readelf","-SW",elf],capture_output=True,text=True).stdout
segs=[]
for line in out.splitlines():
    m=re.match(r"\s*\[\s*\d+\]\s+(\S+)\s+(\S+)\s+([0-9a-f]+)\s+([0-9a-f]+)\s+([0-9a-f]+)",line)
    if m and m.group(2)!="NOBITS":
        segs.append((m.group(1),int(m.group(3),16),int(m.group(4),16),int(m.group(5),16)))
data=open(elf,"rb").read()
def at(target):
    for name,addr,off,size in segs:
        if addr<=target<addr+size:
            fo=off+(target-addr); end=data.find(b"\0",fo,fo+300)
            return repr(data[fo:end].decode("ascii","replace"))
    return None
for t in [0x8862,0x88b4,0x71d5,0x716fa,0x5502c,0x187e8,0x1b0a0a,0x1a0a24,0x1d0a0a,0x71ef,0x72ec,0x19b95,0x1bb49]:
    print(hex(t), "->", at(t))
EOF
echo
echo "=== libbegetutil InitParamWorkSpace symbol ==="
readelf -sW "$E/system/lib64/chipset-sdk-sp/libbegetutil.z.so" | grep -E 'InitParamWorkSpace|GetParamWorkSpace|SystemReadParam|SystemWriteParam|param' | head -20
echo
echo "=== entry / main resolution ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x3b5c0 --stop-address=0x3b640 "$E/system/bin/init" 2>/dev/null
