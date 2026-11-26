#!/bin/bash
set -u
E=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
W=/var/tmp/h7-abi-audit
O=$D/evidence/init-re
B=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
echo "=== init NEEDED ==="
readelf -d "$E/system/bin/init" | grep NEEDED | sed 's/^ *//'
echo
echo "=== find provider of InitParamWorkSpace among init deps ==="
for lib in $(readelf -d "$E/system/bin/init" | grep NEEDED | sed -n 's/.*\[\(.*\)\]/\1/p'); do
  # locate in extracted elf tree or image
  f=$(find "$E" -name "$lib" | head -1)
  if [ -z "$f" ]; then
    f=$(find "$W/mnt-system" -name "$lib" 2>/dev/null | head -1)
    if [ -n "$f" ]; then
      mkdir -p "$E/system/lib64/full"; cp -f "$f" "$E/system/lib64/full/" 2>/dev/null; f="$E/system/lib64/full/$lib"
    fi
  fi
  if [ -n "$f" ]; then
    hit=$(readelf -sW "$f" 2>/dev/null | grep -c InitParamWorkSpace)
    echo "$lib -> ${f} hits=$hit"
  else
    echo "$lib -> NOT FOUND"
  fi
done
echo
echo "=== verify string 0x187e8 in init ==="
python3 - "$E/system/bin/init" 0x187e8 <<'EOF'
import sys,re,subprocess
elf=sys.argv[1]; target=int(sys.argv[2],16)
out=subprocess.run(["readelf","-SW",elf],capture_output=True,text=True).stdout
segs=[]
for line in out.splitlines():
    m=re.match(r"\s*\[\s*\d+\]\s+(\S+)\s+(\S+)\s+([0-9a-f]+)\s+([0-9a-f]+)\s+([0-9a-f]+)",line)
    if m and m.group(2)!="NOBITS":
        segs.append((m.group(1),int(m.group(3),16),int(m.group(4),16),int(m.group(5),16)))
data=open(elf,"rb").read()
for name,addr,off,size in segs:
    if addr<=target<addr+size:
        fo=off+(target-addr)
        end=data.find(b"\0",fo,fo+200)
        print(name, hex(target), repr(data[fo:end].decode("ascii","replace")))
EOF
echo
echo "=== dump InitParamService tail 0x7fa88-0x7fe60 ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x7fa88 --stop-address=0x7fe60 "$E/system/bin/init" > "$O/init-param-service-raw.txt" 2>/dev/null
wc -l "$O/init-param-service-raw.txt"
echo
echo "=== dump ExecReboot 0x57038-0x57600 ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x57038 --stop-address=0x57600 "$E/system/bin/init" > "$O/init-execreboot-raw.txt" 2>/dev/null
wc -l "$O/init-execreboot-raw.txt"
echo
echo "=== init ELF entry point ==="
readelf -h "$E/system/bin/init" | grep -i entry
llvm-objdump -d --no-show-raw-insn --start-address=0x9b980 --stop-address=0x9bc00 "$E/system/bin/init" 2>/dev/null | head -80
