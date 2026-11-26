import pathlib, struct, gzip, hashlib, json
root=pathlib.Path(__file__).resolve().parents[1]
base=root/'outputs/baseline-20261107'
scratch=root/'work/unpacked'
scratch.mkdir(exist_ok=True)
report=[]
for name in ('boot','ramdisk','recovery_ramdisk'):
    b=(base/(name+'.img')).read_bytes()
    assert b[:8]==b'ANDROID!'
    ksize,kaddr,rsize,raddr,ssize,saddr,taddr,page,ver,osver=struct.unpack_from('<10I',b,8)
    align=lambda n:(n+page-1)//page*page
    start=page+align(ksize)
    r=b[start:start+rsize]
    (scratch/(name+'.ramdisk.bin')).write_bytes(r)
    if ksize: (scratch/(name+'.kernel.bin')).write_bytes(b[page:page+ksize])
    entry=dict(image=name,kernel_size=ksize,ramdisk_size=rsize,page_size=page,header_version=ver,cmdline=(b[64:576]+b[608:1632]).split(b'\0')[0].decode('ascii','replace'))
    try:
        c=gzip.decompress(r) if r.startswith(b'\x1f\x8b') else r
        pos=0; files=[]
        while c[pos:pos+6] in (b'070701',b'070702'):
            h=[int(c[pos+6+i*8:pos+14+i*8],16) for i in range(13)]
            size,nlen=h[6],h[11]
            filename=c[pos+110:pos+110+nlen-1].decode('utf-8','replace')
            dataoff=(pos+110+nlen+3)//4*4
            if filename=='TRAILER!!!':break
            files.append(dict(path=filename,size=size,mode=oct(h[1])))
            if filename.endswith(('.rc','.fstab')) or filename.startswith('fstab.'):
                safe=filename.replace('/','_').replace('\\','_')
                (scratch/(name+'_'+safe+'.txt')).write_bytes(c[dataoff:dataoff+size])
            pos=(dataoff+size+3)//4*4
        entry['cpio_files']=files
    except Exception as e:entry['ramdisk_parse_error']=str(e)
    report.append(entry)
(base/'boot-analysis.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
for r in report:print(r['image'],r['kernel_size'],r['ramdisk_size'],r['header_version'],len(r.get('cpio_files',[])))
