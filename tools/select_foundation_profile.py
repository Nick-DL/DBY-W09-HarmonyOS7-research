#!/usr/bin/env python3
"""Create a local minimal profile from an operator-provided original foundation profile."""
import argparse,json
from pathlib import Path
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--input',type=Path,required=True);p.add_argument('--output',type=Path,required=True);p.add_argument('--window-only',action='store_true');a=p.parse_args()
 d=json.loads(a.input.read_text(encoding='utf-8-sig'));keep={4606,4607} if a.window_only else {401,180,501,182,3299,4606,4607}
 selected=[dict(x) for x in d['systemability'] if x['name'] in keep]
 if {x['name'] for x in selected}!=keep:raise ValueError('original profile is missing required services')
 for x in selected:
  if x['name']==4606:x['libpath']='libsms.z.so'
 if a.output.exists():raise ValueError('output exists; preserve it before regeneration')
 a.output.parent.mkdir(parents=True,exist_ok=True);a.output.write_text(json.dumps({'process':d['process'],'systemability':selected},indent=2)+'\n',encoding='utf8',newline='\n');print('Selected service IDs',sorted(keep))
if __name__=='__main__':main()
