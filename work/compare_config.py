from pathlib import Path
import json
import sys
b=Path(__file__).resolve().parents[1]/'outputs/baseline-20261107'
def parse(p):
    result={}
    for s in p.read_text(encoding='utf-8').splitlines():
        if s.startswith('CONFIG_') and '=' in s:
            k,v=s.split('=',1);result[k]=v
        elif s.startswith('# CONFIG_') and s.endswith(' is not set'):
            result[s[2:-11]]='n'
    return result
version=sys.argv[1] if len(sys.argv)>1 else ''
a=parse(b/'kernel.config'); c=parse(b/('source'+version+'-normalized.config'))
diff=[dict(symbol=k,running=v,source_config=c.get(k,'ABSENT')) for k,v in sorted(a.items()) if c.get(k,'ABSENT')!=v]
(b/('config'+version+'-differences.json')).write_text(json.dumps(diff,indent=2),encoding='utf-8')
print('changed/absent symbols:',len(diff))
print('enabled running symbols absent from normalized config:',sum(d['running']!='n' and d['source_config']=='ABSENT' for d in diff))
