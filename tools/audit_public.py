#!/usr/bin/env python3
"""Check publication scope on Git-tracked or staged files; no external services."""
import argparse,json,re,subprocess,sys
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
ALLOWED={'.c','.cpp','.h','.hpp','.inc','.S','.py','.ps1','.sh','.md','.patch','.diff','.ld','.json','.txt','.yml','.yaml'}
NAMES={'.gitignore','.gitattributes','Makefile','CMakeLists.txt','PUBLICATION-MARKER'}
SECRET=[re.compile(x) for x in [r'gh[pousr]_[A-Za-z0-9]{25,}',r'github_pat_[A-Za-z0-9_]{25,}',r'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----']]
def main():
 ap=argparse.ArgumentParser(description=__doc__);g=ap.add_mutually_exclusive_group();g.add_argument('--staged',action='store_true');g.add_argument('--tracked',action='store_true');a=ap.parse_args()
 cmd=['git','diff','--cached','--name-only','--diff-filter=ACMR','-z'] if a.staged else ['git','ls-files','-z']
 result=subprocess.run(cmd,cwd=ROOT,stdout=subprocess.PIPE,check=True);names=[x.decode('utf8') for x in result.stdout.split(b'\0') if x];errors=[];size=0
 indexed={}
 if a.staged and names:
  # One Git batch instead of spawning Git once per file (important on Windows).
  query=('\n'.join(':'+n for n in names)+'\n').encode('utf8')
  batch=subprocess.run(['git','cat-file','--batch'],cwd=ROOT,input=query,stdout=subprocess.PIPE,check=True).stdout
  offset=0
  for name in names:
   end=batch.index(b'\n',offset);header=batch[offset:end].split()
   if len(header)!=3 or header[1]!=b'blob':raise ValueError('missing/non-blob index entry: '+name)
   length=int(header[2]);start=end+1;indexed[name]=batch[start:start+length];offset=start+length+1
 for name in names:
  p=ROOT/name
  if p.is_symlink():errors.append((name,'symlink'));continue
  # Read the index for staged checks, so an unstaged replacement cannot mask staged content.
  data=indexed[name] if a.staged else p.read_bytes()
  size+=len(data)
  if p.suffix not in ALLOWED and p.name not in NAMES:errors.append((name,'unexpected file type'))
  if len(data)>1_000_000:errors.append((name,'oversized text; inspect payload'))
  if data.startswith((b'\x7fELF',b'MZ',b'PK\x03\x04',b'\x1f\x8b')) or b'\0' in data:errors.append((name,'binary payload'))
  try:text=data.decode('utf-8-sig')
  except UnicodeDecodeError:errors.append((name,'not UTF-8'));continue
  for pattern in SECRET:
   if pattern.search(text):errors.append((name,'credential/private key pattern'))
  if re.search(r'(?i)W3VBB2171620559[0]|NickD[L]',text):errors.append((name,'original device/host identifier'))
  if re.search(r'[A-Za-z0-9+/]{12000,}={0,2}',text):errors.append((name,'large encoded block'))
  if name.endswith('/nativetoken.json') or name.endswith('/native_roles.inc'):errors.append((name,'generated donor/identity material'))
 print(json.dumps({'files':len(names),'bytes':size,'errors':errors},ensure_ascii=False,indent=2))
 return 1 if errors or not names else 0
if __name__=='__main__':raise SystemExit(main())
