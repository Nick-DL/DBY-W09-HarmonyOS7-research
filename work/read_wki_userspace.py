import pathlib,re,subprocess,json
root=pathlib.Path(__file__).resolve().parents[1];base=root/'work/wki-w10/W10-base';dest=root/'work/wki-selected';dest.mkdir(exist_ok=True);audit=root/'outputs/wki-donor-audit'
records=[]
def get(image,path,binary=False):
 r=subprocess.run(['dump.erofs','--cat','--path='+path,str(base/(image+'.img'))],capture_output=True)
 if r.returncode or not r.stdout:return
 target=dest/(image+path.replace('/','_'));target.write_bytes(r.stdout)
 records.append(dict(image=image,path=path,bytes=len(r.stdout)))
 if binary and r.stdout.startswith(b'\x7fELF'):
  rr=subprocess.run(['llvm-readelf','-h','-l','-d',str(target)],capture_output=True)
  (audit/(image+path.replace('/','_')+'-elf.txt')).write_bytes(rr.stdout+rr.stderr)
for image,prefix in [('system','/system/etc/init'),('vendor','/etc/init'),('sys_prod','/etc/init')]:
 listing=audit/'filesystem'/(image+prefix.replace('/','_')+'-listing.txt')
 for line in listing.read_text().splitlines():
  m=re.match(r'\s*\d+\s+1\s+(\S+)',line)
  if m and m[1].endswith(('.cfg','.json','.rc')):get(image,prefix+'/'+m[1])
for image,path in [('sys_prod','/etc/param/hw_defaults.para'),('system','/system/etc/param/ohos.para'),('system','/system/etc/param/const.para'),('system','/system/etc/param/window.para'),('system','/system/etc/param/render_service.para'),('system','/system/etc/param/product.para'),('vendor','/etc/param/hw_defaults.para')]:get(image,path)
for path in ['/system/etc/init.cfg','/system/etc/init.without_two_stages.cfg','/system/bin/init','/system/lib/ld-musl-aarch64.so.1','/system/lib64/ld-musl-aarch64.so.1','/system/lib64/libcode_sign_utils.z.so','/system/lib64/libipc_core.z.so','/system/lib64/platformsdk/libipc_core.z.so','/system/lib64/platformsdk/libipc_single.z.so']:
 get('system',path,True)
(audit/'selected-files.json').write_text(json.dumps(records,indent=2))
print('extracted selected files:',len(records))
