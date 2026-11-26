import pathlib,subprocess,json,re,collections,tarfile,posixpath,hashlib,sys
root=pathlib.Path(__file__).resolve().parents[1]
image=root/'work/wki-w10/W10-base/system.img'
mode='gpu' if '--gpu' in sys.argv else 'diagnostic'
stage=root/('work/'+mode+'-root');stage.mkdir(exist_ok=True)
manifest=json.loads((root/'outputs/wki-donor-audit/core-service-dependencies.json').read_text())
known={r['name']:r['path'] for r in manifest['records'] if r['resolved']}
paths=['/system/lib64','/system/lib64/platformsdk','/system/lib64/chipset-sdk-sp','/system/lib64/ndk','/system/lib64/chipset-sdk','/system/lib64/chipset-pub-sdk']
def read(path):
 for _ in range(8):
  data=subprocess.run(['dump.erofs','--cat','--path='+path,str(image)],capture_output=True,check=True).stdout
  if data.startswith(b'\x7fELF'):return path,data
  if not data or len(data)>512:return None
  link=data.decode().strip();path=posixpath.normpath(posixpath.join(posixpath.dirname(path),link))
  if path.startswith('/lib/'):path='/system'+path
 return None
queue=collections.deque(['libsurface.z.so','libdrm.so','libshared_libz.z.so'] if mode=='gpu' else ['/system/bin/sh','/system/bin/hilog','/system/bin/hilogd']);seen=set();records=[]
while queue:
 name=queue.popleft()
 if name in seen:continue
 seen.add(name);found=None
 for candidate in ([name] if name.startswith('/') else ([known[name]] if name in known else [p+'/'+name for p in paths])):
  found=read(candidate)
  if found:break
 if not found:raise RuntimeError('unresolved '+name)
 path,data=found;dest=stage/(name.lstrip('/') if name.startswith('/') else 'lib64/'+name)
 dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(data);dest.chmod(0o755)
 dynamic=subprocess.run(['llvm-readelf','-d',str(dest)],check=True,capture_output=True,text=True).stdout
 needed=re.findall(r'Shared library: \[(.*?)\]',dynamic);queue.extend(needed)
 records.append(dict(name=name,path=path,needed=needed,sha256=hashlib.sha256(data).hexdigest()))
with tarfile.open(root/('work/'+mode+'-tools.tar'),'w') as archive:
 for p in stage.rglob('*'):
  if p.is_file():archive.add(p,arcname=str(p.relative_to(stage)),recursive=False)
(root/('outputs/wki-donor-audit/'+mode+'-tools-manifest.json')).write_text(json.dumps(records,indent=2))
print('Staged',len(records),'ELFs')
