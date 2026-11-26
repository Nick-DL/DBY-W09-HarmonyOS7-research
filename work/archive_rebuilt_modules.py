import pathlib,subprocess,json,hashlib,shutil
root=pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09');out=pathlib.Path('/var/tmp/matepad11-kernel4-compilecheck')
dest=root/'outputs/kernel-compilecheck-20261107/modules';dest.mkdir(exist_ok=True)
exports={line.split()[1]:line.split()[2] for line in (out/'Module.symvers').read_text().splitlines() if len(line.split())>=3}
items=[]
for source in sorted(out.rglob('*.ko')):
 target=dest/source.name;shutil.copyfile(source,target)
 metadata=subprocess.run(['modinfo',str(target)],capture_output=True,text=True,check=True).stdout
 undefined=subprocess.run(['aarch64-linux-gnu-nm','-u',str(target)],capture_output=True,text=True,check=True).stdout
 missing=[];providers={}
 for line in undefined.splitlines():
  parts=line.split()
  if len(parts)<2:continue
  kind,name=parts[-2:]
  if kind!='U':continue
  if name not in exports:missing.append(name)
  elif exports[name]!='vmlinux':providers[name]=exports[name]
 item={'file':target.name,'source':str(source.relative_to(out)),'bytes':target.stat().st_size,'sha256':hashlib.sha256(target.read_bytes()).hexdigest(),'modinfo':metadata,'undefined_not_exported':missing,'external_module_providers':providers}
 items.append(item)
original={p.name for p in (root/'outputs/baseline-20261107/vendor-modules').glob('*.ko')}
report={'status':'compile-only-no-device-deployment','modules':items,'original_modules_without_rebuilt_counterpart':sorted(original-{p['file'] for p in items})}
(dest/'manifest.json').write_text(json.dumps(report,indent=2)+'\n')
for i in items:print(i['file'],'unresolved',len(i['undefined_not_exported']),'module providers',len(i['external_module_providers']))
print('Missing:',report['original_modules_without_rebuilt_counterpart'])
