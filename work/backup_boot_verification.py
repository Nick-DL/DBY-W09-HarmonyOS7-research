import pathlib,subprocess,hashlib,json
root=pathlib.Path(__file__).resolve().parents[1];out=root/'outputs/baseline-20261107';adb=r'D:\Program Files\platform-tools\adb.exe';records=[]
for name in ['vbmeta','recovery_vbmeta','erecovery_vbmeta','vbmeta_system','vbmeta_vendor','vbmeta_odm','vbmeta_cust','vbmeta_hw_product']:
 path='/dev/block/by-name/'+name
 def shell(cmd):return subprocess.check_output([adb,'shell',"su --no-pty -c '"+cmd+"'"],timeout=60)
 size=int(shell('blockdev --getsize64 '+path).strip())
 assert 0<size<4*1024*1024,(name,size)
 data=subprocess.check_output([adb,'exec-out',"su --no-pty -c 'cat "+path+"'"],timeout=60)
 digest=hashlib.sha256(data).hexdigest();remote=shell('sha256sum '+path).decode().split()[0]
 assert len(data)==size and digest==remote,(name,len(data),size,digest,remote)
 target=out/(name+'.img')
 if target.exists():assert hashlib.sha256(target.read_bytes()).hexdigest()==digest
 else:target.write_bytes(data)
 records.append(dict(partition=name,bytes=size,sha256=digest,device_verified=True))
(out/'boot-verification-manifest.json').write_text(json.dumps(records,indent=2))
print('Verified',len(records),'verification partition backups; no partition writes.')
