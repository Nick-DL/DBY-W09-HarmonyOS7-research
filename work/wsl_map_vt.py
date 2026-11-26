import re, subprocess
LIB='/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/composer-probe-root/lib64/libdisplay_composer_hdi_impl_1.5.z.so'
base=0x77bea40000
entries=[0x77bea6d5dc,0x77bea6d608,0x77bea64ef8,0x77bea650d0,0x77bea651ac,0x77bea6532c,0x77bea6540c,0x77bea654ec,0x77bea655cc,0x77bea656ac,0x77bea6578c,0x77bea6586c,0x77bea659a8,0x77bea65a88,0x77bea65b68,0x77bea65d38,0x77bea65eac,0x77bea65f8c,0x77bea66110,0x77bea6627c,0x77bea66498,0x77bea66628,0x77bea66918,0x77bea669f8,0x77bea66ad8,0x77bea66d08,0x77bea66de8,0x77bea66f54,0x77bea67034,0x77bea6703c,0x77bea67034,0x77bea67034,0x77bea67034,0x77bea6711c,0x77bea67034,0x77bea671fc,0x77bea672dc,0x77bea673bc,0x77bea67528,0x77bea6769c]
out=subprocess.run(['readelf','-sW','/tmp/hdi.mini'],capture_output=True,text=True).stdout
syms=[]
for line in out.splitlines():
    p=line.split()
    if len(p)>=8 and p[3]=='FUNC':
        try: v=int(p[1],16); s=int(p[2],10)
        except: continue
        syms.append((v,s,p[7]))
syms.sort()
for i,e in enumerate(entries):
    va=e-base
    hit=[n for v,s,n in syms if v<=va<v+s]
    print(i, hex(va), (hit[0][:110] if hit else '?'))