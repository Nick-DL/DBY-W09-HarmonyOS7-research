from pathlib import Path
from elftools.elf.elffile import ELFFile
import subprocess,shutil,json,hashlib
root=Path(r'D:\MatePad11\HarmonyOS7-DBY-W09');stage=root/'work/ability-service-audit-20261122';lib=stage/'lib64';lib.mkdir(exist_ok=True)
base=root/'work/system-page-bootstrap-20261122'
seeds=[x for x in base.rglob('*.so') if x.name in ['libbms.z.so','libabilityms.z.so','libappms.z.so','libdataobsms.z.so','libcesfwk_services.z.so']]+[stage/'system/lib64/libaccesstoken_manager_service.z.so',stage/'system/lib64/platformsdk/libnativetoken_shared.z.so',stage/'system/lib64/libaccesstoken_json_parse.z.so']
for f in seeds:shutil.copyfile(f,lib/f.name)
for name in ['appspawn','aa']:
 target=stage/'bin'/name;target.parent.mkdir(exist_ok=True);shutil.copyfile(base/'system/bin'/name,target)
present=set(subprocess.check_output([r'D:\Program Files\platform-tools\adb.exe','-s','YOUR_DEVICE_SERIAL','shell',"su --no-pty -c 'ls /data/local/tmp/h7-composer-wrapper-20261114/lib64 /data/local/tmp/h7-composer-wrapper-20261114/vendor/lib64 /data/local/tmp/h7-composer-wrapper-20261114/animation-probe'"],text=True,encoding='utf8').split())
# The next combined bootstrap must also bind/include this verified window stage.
present.update(x.name for x in (root/'work/window-service-audit-20261122/lib64').glob('*.so'))
seven=r'D:\MatePad11\hw-qcom-toolbox_v2.1.0.0_x64\tools\7z.exe';image=root/'work/h7-guest/wki-ext4/system.img';index={}
for line in subprocess.check_output([seven,'l','-ba',str(image)],text=True,encoding='utf8',errors='replace').splitlines():
 row=line.split(None,5)
 if len(row)==6 and row[3].isdigit() and int(row[3])>128 and row[5].startswith('system\\lib64\\') and row[5].endswith('.so'):index.setdefault(row[5].rsplit('\\',1)[-1],[]).append(row[5])
source={x['name']:x['source'] for x in json.loads((stage/'ability-library-manifest.json').read_text(encoding='utf8')).get('libraries',[])} if (stage/'ability-library-manifest.json').exists() else {}
source.update({x.name:str(x.relative_to(root)) for x in seeds})
for depth in range(16):
 local={x.name for x in lib.glob('*.so')};needed=set()
 for f in list(lib.glob('*.so'))+list((stage/'bin').iterdir()):
  with f.open('rb') as stream:
   e=ELFFile(stream);assert e['e_machine']=='EM_AARCH64'
   needed.update(t.needed for t in e.get_section_by_name('.dynamic').iter_tags() if t.entry.d_tag=='DT_NEEDED' and t.needed not in local|present)
 if not needed:break
 paths=[]
 for name in sorted(needed):
  if name not in index:raise RuntimeError('missing source '+name)
  selected=sorted(index[name],key=lambda s:(s.count('\\'),s))[0];paths.append(selected);source[name]=selected
 r=subprocess.run([seven,'x','-y','-o'+str(stage/'source'),str(image),*paths],stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
 if r.returncode:raise RuntimeError(r.stdout)
 for archive in paths:
  f=stage/'source'/Path(archive);shutil.copyfile(f,lib/f.name)
 print('layer',depth,'added',sorted(needed))
else:raise RuntimeError('dependency closure incomplete')
rows=[{'name':f.name,'source':source[f.name],'bytes':f.stat().st_size,'sha256':hashlib.sha256(f.read_bytes()).hexdigest()} for f in sorted(lib.glob('*.so'))]
(stage/'ability-library-manifest.json').write_text(json.dumps({'requires_window_stage_ld_path':True,'libraries':rows},indent=2),encoding='utf8')
print('Prepared',len(rows),'libraries',sum(x['bytes'] for x in rows),'bytes; no ability service launched.')
