#!/usr/bin/env python3
"""Generate local C ABI parameters from the operator's genuine donor init configs."""
import argparse,json
from pathlib import Path
ROLES=['accesstoken_service','samgr','param_watcher','render_service','foundation','appspawn']
def main():
 ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--cfg-dir',type=Path,required=True);ap.add_argument('--output',type=Path,required=True);ap.add_argument('--lab-uid',type=int,required=True)
 a=ap.parse_args();found={}
 for p in sorted(a.cfg_dir.glob('*.cfg')):
  for service in json.loads(p.read_text(encoding='utf-8-sig')).get('services',[]):
   if service.get('name') in ROLES:
    if service['name'] in found:raise ValueError('duplicate role '+service['name'])
    found[service['name']]=service
 missing=set(ROLES)-found.keys()
 if missing:raise ValueError('missing original service configs: '+str(sorted(missing)))
 if a.output.exists():raise ValueError('output exists; inspect/preserve before regenerating')
 if a.lab_uid<0:raise ValueError('UID must be nonnegative')
 out=['// Generated locally from donor cfg. Do not publish this generated file.','// Linux caps are not d-caps; lab UID is an explicit development choice.'];rows=[]
 for i,n in enumerate(ROLES):
  r=found[n];counts=[];ptrs=[]
  for j,key in enumerate(['d-caps','permission','permission_acls']):
   values=r.get(key,[])
   if not isinstance(values,list) or not all(isinstance(t,str) for t in values):raise ValueError('invalid '+key)
   counts.append(len(values));ident=f'role_{i}_{j}';ptrs.append(ident if values else 'nullptr')
   if values:out.append('static const char *'+ident+'[] = {'+','.join(json.dumps(t) for t in values)+'};')
  rows.append('{'+','.join(map(str,counts))+','+','.join(ptrs)+','+json.dumps(n)+','+json.dumps(r.get('apl','system_basic'))+','+str(a.lab_uid)+'}')
 out.append('static NativeTokenInfoParams roles[] = {\n'+',\n'.join(rows)+'\n};')
 a.output.parent.mkdir(parents=True,exist_ok=True);a.output.write_text('\n'.join(out)+'\n',encoding='utf8',newline='\n');print('Generated',len(rows),'roles; lab UID',a.lab_uid)
if __name__=='__main__':main()
