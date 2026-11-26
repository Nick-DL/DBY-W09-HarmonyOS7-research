import pathlib,sys,json,xml.etree.ElementTree as ET,importlib.util,zipfile,concurrent.futures
root=pathlib.Path(__file__).resolve().parents[1];out=root/'outputs/wki-donor-audit'
spec=importlib.util.spec_from_file_location('ota',root/'work/samsung-reference/scripts/probe_huawei_ota.py');ota=importlib.util.module_from_spec(spec);spec.loader.exec_module(ota)
def inspect(r):
 name=r['name'];tree=ET.fromstring(r['xml']);f=next(x for x in tree.findall('./files/file') if x.findtext('spath','').endswith('.zip'))
 url=r['url'].rsplit('/',1)[0]+'/'+f.findtext('spath')
 report=dict(name=name,url=url,listed_size=int(f.findtext('size')),listed_sha256=f.findtext('sha256'),scope='Remote ZIP metadata only; full archive digest and signatures not yet verified')
 try:
  src=ota.RemoteFile(url);report.update(bytes=src.size,etag=src.etag,members=[],metadata={})
  if src.size!=report['listed_size']:raise ValueError('filelist size mismatch')
  with zipfile.ZipFile(src) as z:
   for e in z.infolist():
    report['members'].append(dict(name=e.filename,size=e.file_size,compressed_size=e.compress_size,method=e.compress_type,header_offset=e.header_offset,crc32=f'{e.CRC:08x}'))
    if e.file_size<=128*1024 and e.compress_size<=128*1024 and (e.filename in ('packageinfo.mbn','package_info','VERSION.mbn') or e.filename.endswith(('.xml','.json','.txt'))):report['metadata'][e.filename]=z.read(e).decode('utf8','replace')
  report['transferred_bytes']=src.transferred
 except Exception as e:report['error']=str(e)
 (out/(name+'-zip-metadata.json')).write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf8')
 print(json.dumps(report,ensure_ascii=False),flush=True)
 return report
items=json.loads((out/'filelists.json').read_text(encoding='utf8'))
with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool: reports=list(pool.map(inspect,items))
(out/'packages.json').write_text(json.dumps(reports,ensure_ascii=False,indent=2),encoding='utf8')
