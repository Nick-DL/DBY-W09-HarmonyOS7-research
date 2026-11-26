import pathlib,subprocess,hashlib,json,time
root=pathlib.Path(__file__).resolve().parents[1]
adb=r'D:\Program Files\platform-tools\adb.exe'
source=root/'work/wki-w10/W10-base/system.img'
target='/data/h7-port-test-store/system.img'
def shell(command):
 return subprocess.run([adb,'shell','-T',"su --no-pty -c '"+command+"'"],check=True,capture_output=True,text=True,timeout=180).stdout.strip()
with source.open('rb') as f: expected=hashlib.file_digest(f,'sha256').hexdigest()
print('Source bytes',source.stat().st_size,'sha256',expected,flush=True)
start=time.time()
temporary='/data/local/tmp/h7-system-image-transfer.img'
subprocess.run([adb,'push',str(source),temporary],check=True,timeout=300)
shell('cp '+temporary+' '+target+'.partial && chmod 600 '+target+'.partial')
actual=shell('sha256sum '+target+'.partial').split()[0]
assert actual==expected,(actual,expected)
shell('mv '+target+'.partial '+target)
shell('rm '+temporary)
flags=shell('lsattr '+target)
record=dict(target=target,bytes=source.stat().st_size,sha256=actual,flags=flags,elapsed_seconds=round(time.time()-start,2))
(root/'outputs/wki-donor-audit/device-system-image.json').write_text(json.dumps(record,indent=2))
print(record,flush=True)
