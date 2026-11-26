import pathlib,json,importlib.util,zipfile,hashlib,urllib.request
root=pathlib.Path(__file__).resolve().parents[1];out=root/'outputs/wki-donor-audit'
spec=importlib.util.spec_from_file_location('ota',root/'work/samsung-reference/scripts/probe_huawei_ota.py');ota=importlib.util.module_from_spec(spec);spec.loader.exec_module(ota)
reports=json.loads((out/'packages.json').read_text(encoding='utf8'));summaries=[]
for r in reports:
 if r['name'].endswith('-base'):
  remote=ota.RemoteFile(r['url'])
  with zipfile.ZipFile(remote) as z:
   with z.open('update.bin') as f: data=f.read(65536)
  (out/(r['name']+'-update-prefix.bin')).write_bytes(data)
  summary=dict(name=r['name'],prefix_hex=data[:128].hex(),transferred_bytes=remote.transferred)
  summaries.append(summary)
 elif r['name'].endswith('-cust'):
  with urllib.request.urlopen(r['url'],timeout=30) as response:data=response.read(r['bytes']+1)
  assert len(data)==r['bytes']
  sha=hashlib.sha256(data).hexdigest();assert sha.upper()==r['listed_sha256']
  (out/(r['name']+'.zip')).write_bytes(data)
  summaries.append(dict(name=r['name'],bytes=len(data),verified_sha256=sha))
(out/'payload-inspection.json').write_text(json.dumps(summaries,indent=2),encoding='utf8')
print(json.dumps(summaries,indent=2))
