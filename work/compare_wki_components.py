import json,pathlib,struct
root=pathlib.Path(__file__).resolve().parents[1];out=root/'outputs/wki-donor-audit';packages=json.loads((out/'packages.json').read_text(encoding='utf8'));tables={}
for model in ('W10','W00'):
 h=(out/(model+'-base-update-prefix.bin')).read_bytes();kind,length=struct.unpack_from('<HH',h,0xb0)
 if kind!=5 or not length or length%87 or 0xb4+length>len(h):raise ValueError('Unexpected component table')
 entries=[]
 for off in range(0xb4,0xb4+length,87):
  e=h[off:off+87];name=e[:32].split(b'\0')[0].decode().removeprefix('/')
  if not name or '/' in name:raise ValueError('Unsafe component name')
  entries.append(dict(name=name,size=struct.unpack_from('<Q',e,47)[0],sha256=e[55:87].hex()))
 r=next(r for r in packages if r['name']==model+'-base');m=next(m for m in r['members'] if m['name']=='update.bin')
 start=m['size']-sum(e['size'] for e in entries)
 assert 0xb4+length<=start<=1048576
 for e in entries:e['offset']=start;start+=e['size']
 assert start==m['size']
 tables[model]={e['name']:e for e in entries}
 (out/(model+'-base-components.json')).write_text(json.dumps(entries,indent=2),encoding='utf8')
diff=[]
for name in sorted(tables['W10'].keys()|tables['W00'].keys()):
 a=tables['W10'].get(name);b=tables['W00'].get(name)
 diff.append(dict(name=name,same=bool(a and b and a['size']==b['size'] and a['sha256']==b['sha256']),W10=a,W00=b))
(out/'component-comparison.json').write_text(json.dumps(diff,indent=2),encoding='utf8')
for d in diff:print(d['name'], 'SAME' if d['same'] else 'DIFFERENT',d['W10']['size'] if d['W10'] else '-')
