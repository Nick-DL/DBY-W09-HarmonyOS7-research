from elftools.elf.elffile import ELFFile
from capstone import *
import sys
p=r"D:\MatePad11\HarmonyOS7-DBY-W09\work\composer-probe-root\system\bin\samgr"
addr=int(sys.argv[1],16) if len(sys.argv)>1 else 0x910b8
size=int(sys.argv[2],16) if len(sys.argv)>2 else 0x324
f=open(p,'rb'); e=ELFFile(f)
for s in e.iter_sections():
    if s['sh_addr']<=addr<s['sh_addr']+s['sh_size']:
        off=s['sh_offset']+addr-s['sh_addr']
        f.seek(off); data=f.read(size); break
md=Cs(CS_ARCH_ARM64, CS_MODE_ARM)
for ins in md.disasm(data, addr):
    print("%08x  %-8s %-8s %s" % (ins.address, ins.bytes.hex(), ins.mnemonic, ins.op_str))
