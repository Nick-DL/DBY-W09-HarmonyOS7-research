from pathlib import Path
from elftools.elf.elffile import ELFFile
import lzma,io,capstone,sys
f=Path(sys.argv[1]);needle=sys.argv[2];mode=sys.argv[3] if len(sys.argv)>3 else 'all'
with f.open('rb') as h:
 e=ELFFile(h);tabs=[e.get_section_by_name('.dynsym'),e.get_section_by_name('.symtab')];debug=e.get_section_by_name('.gnu_debugdata')
 if debug:
  inner=ELFFile(io.BytesIO(lzma.decompress(debug.data())));tabs.append(inner.get_section_by_name('.symtab'))
 syms=[s for t in tabs if t for s in t.iter_symbols()]
 exact={s['st_value']:s.name for s in syms if s['st_value']}
 sy=next(s for s in syms if needle in s.name and s['st_value'] and s['st_size']>4)
 addr=sy['st_value'];size=sy['st_size'];text=next(t for t in e.iter_sections() if t['sh_addr']<=addr<t['sh_addr']+t['sh_size']);data=text.data()
 plt={};rels=e.get_section_by_name('.rela.plt');ds=e.get_section_by_name('.dynsym');ps=e.get_section_by_name('.plt')
 if rels:
  for j,r in enumerate(rels.iter_relocations()):plt[ps['sh_addr']+32+j*16]=ds.get_symbol(r['r_info_sym']).name
 md=capstone.Cs(capstone.CS_ARCH_ARM64,capstone.CS_MODE_LITTLE_ENDIAN);out=[sy.name+' '+hex(addr)+' size='+str(size)]
 for i in md.disasm(data[addr-text['sh_addr']:addr-text['sh_addr']+size],addr):
  dest=int(i.op_str[1:],16) if i.mnemonic=='bl' and i.op_str.startswith('#0x') else 0
  line=f'{i.address:08x}: {i.mnemonic:8} {i.op_str:30} {plt.get(dest,exact.get(dest,""))}'
  out.append(line)
  if mode=='all' or i.mnemonic in ['bl','blr','ret']:print(line)
 if len(sys.argv)>4:Path(sys.argv[4]).write_text('\n'.join(out),encoding='utf8')
