import pathlib,shutil,hashlib,json,subprocess
root=pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09')
src=pathlib.Path('/var/tmp/matepad11-kernel4-compilecheck')
dest=root/'outputs/kernel-compilecheck-20261107'; dest.mkdir(exist_ok=True)
files=['arch/arm64/boot/Image.gz','.config','System.map','Module.symvers','include/generated/utsrelease.h','certs/signing_key.x509']
manifest=[]
for name in files:
 p=src/name
 if not p.exists():
  manifest.append({'source':name,'missing':True});continue
 target=dest/('kernel.config' if name=='.config' else p.name)
 shutil.copyfile(p,target)
 manifest.append({'source':name,'file':target.name,'bytes':target.stat().st_size,'sha256':hashlib.sha256(target.read_bytes()).hexdigest()})
tools={tool:subprocess.run([tool,'--version'],capture_output=True,text=True).stdout.splitlines()[0] for tool in ['clang','aarch64-linux-gnu-ld','llvm-ar']}
(dest/'manifest.json').write_text(json.dumps({'status':'compilecheck-only-not-flashable','files':manifest,'toolchain':tools,'private_key_archived':False},indent=2)+'\n')
print(json.dumps(manifest,indent=2))
