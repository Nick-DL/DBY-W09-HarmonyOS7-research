import pathlib,hashlib,json,concurrent.futures
src=pathlib.Path(r'C:\Users\LOCAL_USER\Documents\Codex\2026-11-07\bl-root-matepad-11-865-harmonyos7')
dst=pathlib.Path(r'D:\MatePad11\HarmonyOS7-DBY-W09')
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(8<<20),b''):h.update(b)
 return h.hexdigest()
files=[p for p in src.rglob('*') if p.is_file()]
def check(p):
 rel=p.relative_to(src);q=dst/rel
 assert q.is_file() and p.stat().st_size==q.stat().st_size,str(rel)
 a=sha(p);assert a==sha(q),str(rel)
 return dict(path=str(rel),bytes=p.stat().st_size,sha256=a)
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:records=list(pool.map(check,files))
(dst/'outputs/migration-manifest.json').write_text(json.dumps(records,indent=2),encoding='utf8')
print('Verified',len(records),'files;',sum(r['bytes'] for r in records),'bytes',flush=True)
