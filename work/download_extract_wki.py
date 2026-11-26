import pathlib,json,hashlib,urllib.request,concurrent.futures,time,os,zipfile,struct
root=pathlib.Path(__file__).resolve().parents[1];audit=root/'outputs/wki-donor-audit';work=root/'work/wki-w10';work.mkdir(exist_ok=True)
CHUNK=16<<20
def digest_file(path):
 h=hashlib.sha256()
 with path.open('rb') as f:
  for b in iter(lambda:f.read(16<<20),b''):h.update(b)
 return h.hexdigest()
def download(r):
 dest=work/(r['name']+'.zip');part=dest.with_suffix('.zip.part');statepath=dest.with_suffix('.json')
 expected=r['listed_sha256'].lower();size=r['bytes']
 if dest.exists():
  assert dest.stat().st_size==size and digest_file(dest)==expected
  return dest
 identity={k:r[k] for k in ('url','bytes','etag','listed_sha256')}
 if statepath.exists():
  state=json.loads(statepath.read_text());assert state['identity']==identity and part.exists()
 else:
  assert not part.exists();part.touch();state=dict(identity=identity,done={})
 with part.open('rb') as f:
  for key,sha in state['done'].items():
   start=int(key)*CHUNK;f.seek(start);assert hashlib.sha256(f.read(min(CHUNK,size-start))).hexdigest()==sha
 def fetch(i):
  start=i*CHUNK;end=min(size,start+CHUNK)-1
  for attempt in range(5):
   try:
    req=urllib.request.Request(r['url'],headers={'Range':f'bytes={start}-{end}','If-Match':r['etag'],'Accept-Encoding':'identity'})
    with urllib.request.urlopen(req,timeout=45) as response:
     assert response.status==206 and response.headers.get('Content-Range')==f'bytes {start}-{end}/{size}' and response.headers.get('ETag')==r['etag']
     data=response.read(end-start+2)
    assert len(data)==end-start+1
    with part.open('r+b',buffering=0) as f:
     f.seek(start);view=memoryview(data)
     while view:view=view[f.write(view):]
     os.fsync(f.fileno())
    return str(i),hashlib.sha256(data).hexdigest()
   except Exception:
    if attempt==4:raise
    time.sleep(2*(attempt+1))
 pending=[i for i in range((size+CHUNK-1)//CHUNK) if str(i) not in state['done']]
 last=0
 with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
  for future in concurrent.futures.as_completed([pool.submit(fetch,i) for i in pending]):
   key,sha=future.result();state['done'][key]=sha
   tmp=statepath.with_suffix('.tmp');tmp.write_text(json.dumps(state));tmp.replace(statepath)
   if time.monotonic()-last>15:
    done=sum(min(CHUNK,size-int(k)*CHUNK) for k in state['done']);print(r['name'],f'{done/size:.1%}',flush=True);last=time.monotonic()
 assert part.stat().st_size==size
 print(r['name'],'verifying full SHA-256',flush=True)
 assert digest_file(part)==expected
 part.replace(dest);print(r['name'],'archive verified',flush=True)
 return dest
def extract(r,path):
 dest=work/r['name'];dest.mkdir(exist_ok=True)
 wanted={'package_info','system','sys_prod','vendor','chip_prod','cust','preload','boot','ramdisk'}
 records=[]
 with zipfile.ZipFile(path) as z:
  info=z.getinfo('update.bin')
  with z.open(info) as f:
   header=f.read(65536);kind,length=struct.unpack_from('<HH',header,0xb0)
   assert kind==5 and length%87==0 and 0xb4+length<=len(header)
   entries=[]
   for off in range(0xb4,0xb4+length,87):
    e=header[off:off+87];name=e[:32].split(b'\0')[0].decode().removeprefix('/')
    assert name and '/' not in name and '\\' not in name and name not in ('.','..')
    entries.append(dict(name=name,size=struct.unpack_from('<Q',e,47)[0],sha256=e[55:87].hex()))
   start=info.file_size-sum(e['size'] for e in entries);assert 0xb4+length<=start<=len(header)
   prefix=memoryview(header)[start:]
   for e in entries:
    h=hashlib.sha256();remaining=e['size'];output=(dest/(e['name']+'.img.part')).open('wb') if e['name'] in wanted else None
    try:
     while remaining:
      if prefix:
       n=min(remaining,len(prefix));data=prefix[:n];prefix=prefix[n:]
      else:data=f.read(min(4<<20,remaining))
      if not data:raise EOFError(e['name'])
      h.update(data)
      if output:output.write(data)
      remaining-=len(data)
    finally:
     if output:output.close()
    assert h.hexdigest()==e['sha256'],e['name']+' digest mismatch'
    if output:(dest/(e['name']+'.img.part')).replace(dest/(e['name']+'.img'))
    records.append(dict(**e,verified=True,extracted=output is not None))
    (audit/(r['name']+'-verified-components.json')).write_text(json.dumps(records,indent=2))
    if output:print(r['name'],'component verified',e['name'],e['size'],flush=True)
   assert not prefix and f.read(1)==b''
 print(r['name'],'payload and ZIP CRC verified',flush=True)
 return dict(name=r['name'],archive_sha256=digest_file(path),components=len(records),payload_crc_verified=True)
reports=json.loads((audit/'packages.json').read_text(encoding='utf8'));results=[]
for name in ('W10-base','W10-preload'):
 r=next(r for r in reports if r['name']==name)
 results.append(extract(r,download(r)))
(audit/'download-extraction-result.json').write_text(json.dumps(results,indent=2))
