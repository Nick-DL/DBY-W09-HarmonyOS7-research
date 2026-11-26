import pathlib,subprocess,posixpath,re,json,collections,configparser,sys,functools
root=pathlib.Path(__file__).resolve().parents[1];image=root/'work/wki-w10/W10-base/system.img';scratch=root/'work/init-dependencies';scratch.mkdir(exist_ok=True)
@functools.lru_cache(maxsize=4096)
def read(path,depth=0):
 if depth>8:return None
 img=image;inner=path
 for prefix in ('/vendor/','/chip_prod/','/sys_prod/'):
  if path.startswith(prefix):img=image.parent/(prefix.strip('/')+'.img');inner=path[len(prefix)-1:]
 p=subprocess.run(['dump.erofs','--cat','--path='+inner,str(img)],capture_output=True)
 data=p.stdout
 if data.startswith(b'\x7fELF'):return path,data
 if data and len(data)<512:
  try:link=data.decode().strip()
  except UnicodeError:return None
  if '\n' not in link and ('/' in link or link.endswith('.so')):
   dest=posixpath.normpath(posixpath.join(posixpath.dirname(path),link))
   if dest.startswith('/lib/'):dest='/system'+dest
   return read(dest,depth+1)
 return None
namespace=subprocess.run(['dump.erofs','--cat','--path=/system/etc/ld-musl-namespace-aarch64.ini',str(image)],capture_output=True,text=True).stdout
(root/'outputs/wki-donor-audit/linker-namespace.ini').write_text(namespace)
config=configparser.ConfigParser();config.read_string(namespace)
paths=config['systemscence']['namespace.default.lib.paths'].split(':')+config['systemscence']['namespace.ndk.lib.paths'].split(':')
roots=sys.argv[1:] or ['/system/bin/init']
queue=collections.deque(roots);seen=set();records=[]
while queue and len(seen)<400:
 name=queue.popleft()
 if name in seen:continue
 seen.add(name);found=None
 candidates=[name] if name.startswith('/') else [p+'/'+name for p in paths]
 for path in candidates:
  found=read(path)
  if found:break
 if not found:records.append(dict(name=name,resolved=False));continue
 path,data=found;f=scratch/(str(len(records))+'.elf');f.write_bytes(data)
 p=subprocess.run(['llvm-readelf','-d','-l',str(f)],capture_output=True,text=True)
 needed=re.findall(r'Shared library: \[(.*?)\]',p.stdout);interp=re.findall(r'Requesting program interpreter: (.*?)\]',p.stdout)
 records.append(dict(name=name,path=path,bytes=len(data),resolved=True,needed=needed,interpreter=interp))
 queue.extend(needed)
out=root/('outputs/wki-donor-audit/core-service-dependencies.json' if len(roots)>1 else 'outputs/wki-donor-audit/init-dependencies.json');out.write_text(json.dumps(dict(roots=roots,scope='Static DT_NEEDED closure using systemscence default + inherited ndk paths from donor namespace ini. Does not prove runtime symbol resolution, actual namespace selection or dlopen coverage.',records=records,truncated=bool(queue)),indent=2))
print('Nodes',len(records),'unresolved',[r['name'] for r in records if not r['resolved']])
