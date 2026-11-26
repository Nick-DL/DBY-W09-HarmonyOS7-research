import pathlib,subprocess,tempfile,json,struct
root=pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09');mods=root/'outputs/baseline-20261107/vendor-modules'
sym={}
for line in (root/'outputs/kernel-compilecheck-20261107/Module.symvers').read_text().splitlines():
 parts=line.split()
 if len(parts)>1:sym[parts[1]]=int(parts[0],16)
results=[]
with tempfile.TemporaryDirectory() as tmp:
 for mod in sorted(mods.glob('*.ko')):
  info=subprocess.run(['modinfo',str(mod)],capture_output=True,text=True)
  meta={}
  for line in info.stdout.splitlines():
   if ':' in line:
    key,value=line.split(':',1)
    if key in ['vermagic','signer','sig_key','sig_hashalgo','depends']:meta[key]=value.strip()
  section=pathlib.Path(tmp)/'versions'
  if section.exists():section.unlink()
  r=subprocess.run(['aarch64-linux-gnu-objcopy','--dump-section',f'__versions={section}',str(mod),str(pathlib.Path(tmp)/'discard.elf')],capture_output=True)
  matches=[];mismatch=[];missing=[]
  if section.exists():
   data=section.read_bytes()
   for offset in range(0,len(data),64):
    chunk=data[offset:offset+64]
    if len(chunk)!=64:raise ValueError('unexpected version entry')
    crc=struct.unpack_from('<Q',chunk)[0];name=chunk[8:].split(b'\0')[0].decode()
    if name not in sym:missing.append(name)
    elif sym[name]!=crc:mismatch.append({'symbol':name,'module_crc':hex(crc),'build_crc':hex(sym[name])})
    else:matches.append(name)
  raw=mod.read_bytes();marker=b'~Module signature appended~\n';pos=raw.rfind(marker)
  results.append({'module':mod.name,'metadata':meta,'crc_matches':len(matches),'crc_mismatches':mismatch,'symbols_absent_from_build':missing,'versions_section_present':section.exists(),'signature_marker':pos>=0,'bytes_after_signature_marker':len(raw)-pos-len(marker) if pos>=0 else None})
(root/'outputs/wki-donor-audit/module-abi-comparison.json').write_text(json.dumps(results,indent=2)+'\n')
for item in results:print(item['module'],item['metadata'].get('vermagic'), 'match',item['crc_matches'],'mismatch',len(item['crc_mismatches']),'missing',len(item['symbols_absent_from_build']),'signed',item['signature_marker'])
