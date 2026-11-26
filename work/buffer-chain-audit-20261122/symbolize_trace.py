from pathlib import Path
from elftools.elf.elffile import ELFFile
import re,lzma,io,sys
root=Path(r'D:\MatePad11\HarmonyOS7-DBY-W09');audit=root/'work/buffer-chain-audit-20261122'
lines=Path(sys.argv[1]).read_text(encoding='utf8',errors='replace').splitlines();tag=sys.argv[2] if len(sys.argv)>2 else 'FAULT'
pcs=[];maps=[]
for line in lines:
 if line.startswith(tag+'_CALLER'):
  m=re.search(r'pc=([0-9a-f]+)',line)
  if m:pcs.append(('pc',int(m[1],16)))
 elif line.startswith(tag+'_FRAME'):
  m=re.search(r'depth=(\d+) lr=([0-9a-f]+)',line)
  if m and int(m[1])<12:pcs.append(('lr'+m[1],int(m[2],16)))
 m=re.match(r'([0-9a-f]+)-([0-9a-f]+)\s+\S+\s+([0-9a-f]+)\s+\S+\s+\d+\s+(.+)',line)
 if m:maps.append((int(m[1],16),int(m[2],16),int(m[3],16),m[4]))
for label,pc in pcs:
 m=next((v for v in reversed(maps) if v[0]<=pc<v[1]),None)
 if not m:print(label,hex(pc),'UNMAPPED');continue
 lo,hi,off,path=m;name=Path(path).name
 candidates=[root/'work/composer-probe-root'/path.lstrip('/'),root/'work/loader-test-root'/path.lstrip('/'),root/'work/bootanimation-donor'/name,audit/name]
 f=next((v for v in candidates if v.is_file()),None)
 if not f:print(label,name,hex(pc-lo+off),'NO_LOCAL');continue
 e=ELFFile(io.BytesIO(f.read_bytes()));fo=pc-lo+off;seg=next((s for s in e.iter_segments() if s['p_type']=='PT_LOAD' and s['p_offset']<=fo<s['p_offset']+s['p_filesz']),None)
 if not seg:continue
 va=fo-seg['p_offset']+seg['p_vaddr'];tabs=[e.get_section_by_name('.dynsym'),e.get_section_by_name('.symtab')];d=e.get_section_by_name('.gnu_debugdata')
 if d:ee=ELFFile(io.BytesIO(lzma.decompress(d.data())));tabs.append(ee.get_section_by_name('.symtab'))
 ss=[s for t in tabs if t for s in t.iter_symbols() if s['st_value']<=va<s['st_value']+s['st_size'] and s['st_shndx']!='SHN_UNDEF'];sy=min(ss,key=lambda s:s['st_size']) if ss else None
 print(label,name,hex(va),(sy.name+'+'+hex(va-sy['st_value'])) if sy else '?')
