#!/usr/bin/env python3
"""Recreate hash-pinned local material from operator-provided files. No networking/device access."""
import argparse,hashlib,json,os,subprocess,tempfile
from pathlib import Path,PurePosixPath
ROOT=Path(__file__).resolve().parents[1]
def mapping(values):
 result={}
 for item in values:
  key,sep,value=item.partition('=')
  if not sep or not key or not value or key in result:raise ValueError('use unique PARTITION=PATH mappings')
  result[key]=Path(value).expanduser().resolve()
 return result
def digest(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(1<<20),b''):h.update(b)
 return h.hexdigest()
def inside(path,base):
 p=path.resolve()
 if not p.is_relative_to(base.resolve()):raise ValueError('path escapes allowed root: '+str(path))
 return p
def main():
 ap=argparse.ArgumentParser(description=__doc__)
 ap.add_argument('--manifest',type=Path,default=ROOT/'manifests/donor-files.json')
 ap.add_argument('--group',action='append',choices=['build','window','ability','config','all'],default=[])
 ap.add_argument('--root',action='append',default=[],metavar='PARTITION=DIR')
 ap.add_argument('--image',action='append',default=[],metavar='PARTITION=IMAGE')
 ap.add_argument('--sevenzip',default='7z');ap.add_argument('--apply',action='store_true')
 args=ap.parse_args();roots=mapping(args.root);images=mapping(args.image)
 groups=set(args.group or ['build']);rows=json.loads(args.manifest.read_text(encoding='utf8'))['files'];count=0
 for row in rows:
  if 'all' not in groups and row['group'] not in groups:continue
  archive=PurePosixPath(row['archive_path'])
  if archive.is_absolute() or '..' in archive.parts:raise ValueError('invalid archive path')
  target=inside(ROOT/row['target'],ROOT)
  print(('APPLY' if args.apply else 'PLAN'),row['partition'],str(archive),'->',row['target'])
  count+=1
  if not args.apply:continue
  if target.exists():
   if target.is_file() and target.stat().st_size==row['bytes'] and digest(target)==row['sha256']:continue
   raise ValueError('existing target differs; preserve and inspect it first: '+row['target'])
  partition=row['partition'];source=None
  if partition in roots:
   base=roots[partition];candidates=[inside(base/str(archive),base)]
   if archive.parts[0]==partition:candidates.append(inside(base/Path(*archive.parts[1:]),base))
   source=next((p for p in candidates if p.is_file() and p.stat().st_size==row['bytes'] and digest(p)==row['sha256']),None)
   if source is None:raise ValueError('no matching source/hash under supplied root: '+str(archive))
  elif partition not in images:raise ValueError('provide --root or --image for '+partition)
  target.parent.mkdir(parents=True,exist_ok=True)
  fd,tmp=tempfile.mkstemp(prefix='.material-',suffix='.part',dir=target.parent);tmp=Path(tmp)
  try:
   with os.fdopen(fd,'wb') as out:
    if source:
     with source.open('rb') as f:
      for b in iter(lambda:f.read(1<<20),b''):out.write(b)
    else:
     result=subprocess.run([args.sevenzip,'x','-so','-bd',str(images[partition]),str(archive)],stdout=out,stderr=subprocess.PIPE)
     if result.returncode:raise RuntimeError('7z failed; for EROFS first extract locally and use --root. '+result.stderr.decode('utf8','replace')[:600])
   if tmp.stat().st_size!=row['bytes'] or digest(tmp)!=row['sha256']:raise ValueError('size/SHA256 mismatch for '+str(archive))
   os.replace(tmp,target)
  finally:
   if tmp.exists():tmp.unlink()
 print('Validated plan entries:',count)
 return 0
if __name__=='__main__':raise SystemExit(main())
