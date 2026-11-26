import pathlib,json,subprocess,tarfile,hashlib
root=pathlib.Path(__file__).resolve().parents[1];stage=root/'work/loader-test-root';stage.mkdir(exist_ok=True);image=root/'work/wki-w10/W10-base/system.img'
def get(path):
 p=subprocess.run(['dump.erofs','--cat','--path='+path,str(image)],capture_output=True,check=True)
 assert p.stdout.startswith(b'\x7fELF'),path
 return p.stdout
records=json.loads((root/'outputs/wki-donor-audit/init-dependencies.json').read_text())['records'];manifest=[]
for r in records:
 assert r['resolved'];data=get(r['path'])
 target=stage/('system/bin/init' if r['name'].startswith('/') else 'lib64/'+r['name'])
 target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(data);target.chmod(0o755)
 manifest.append(dict(path=str(target.relative_to(stage)),sha256=hashlib.sha256(data).hexdigest()))
loader=stage/'lib/ld-musl-aarch64.so.1';loader.parent.mkdir(exist_ok=True);loader.write_bytes(get('/system/lib/ld-musl-aarch64.so.1'));loader.chmod(0o755)
with tarfile.open(root/'work/loader-test.tar','w') as t:
 for p in stage.rglob('*'):
  if p.is_file():t.add(p,arcname=str(p.relative_to(stage)),recursive=False)
(root/'outputs/wki-donor-audit/loader-test-manifest.json').write_text(json.dumps(manifest,indent=2))
print('Staged',len(records),'ELFs and donor loader. No init configs, device nodes, proc or mounts.')
