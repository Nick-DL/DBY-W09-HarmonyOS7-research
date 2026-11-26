import subprocess, os
LIB='/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/composer-probe-root/lib64/libdisplay_composer_hdi_impl_1.5.z.so'
dd='/tmp/hdi.debugdata'
if not os.path.exists('/tmp/hdi.mini'):
    subprocess.run(['objcopy','--dump-section','.gnu_debugdata='+dd,LIB],check=False)
    with open('/tmp/hdi.mini','wb') as f:
        subprocess.run(['xz','-dc',dd],stdout=f,check=False)
out=subprocess.run(['readelf','-sW','/tmp/hdi.mini'],capture_output=True,text=True).stdout
syms=[]
for line in out.splitlines():
    p=line.split()
    if len(p)>=8 and p[3]=='FUNC':
        try: v=int(p[1],16); s=int(p[2],10)
        except: continue
        syms.append((v,s,p[7]))
syms.sort()
print("funcs:", len(syms))
for v,s,n in syms:
    if 'CreateLayer' in n or 'Commit' in n or 'SetLayerBuffer' in n:
        print(hex(v), n[:100])