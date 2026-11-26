import subprocess,pathlib,json,hashlib,tarfile,io
root=pathlib.Path(__file__).resolve().parents[1]
dest=root/'outputs/baseline-20261107/vendor-modules';dest.mkdir(exist_ok=True)
adb=r'D:\Program Files\platform-tools\adb.exe'
r=subprocess.run([adb,'exec-out',"su --no-pty -c 'tar -cf - -C /vendor/lib/modules .'"],capture_output=True)
r.check_returncode()
with tarfile.open(fileobj=io.BytesIO(r.stdout)) as archive:
 archive.extractall(dest,filter='data')
items=[{'file':str(p.relative_to(dest)),'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()} for p in dest.rglob('*') if p.is_file() and p.name!='manifest.json']
(dest/'manifest.json').write_text(json.dumps(items,indent=2)+'\n')
print('files',len(items))
