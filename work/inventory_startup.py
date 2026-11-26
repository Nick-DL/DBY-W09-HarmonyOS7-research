import pathlib,json
root=pathlib.Path(__file__).resolve().parents[1];services=[];commands=[];errors=[]
for p in (root/'work/wki-selected').glob('*cfg'):
 try:d=json.loads(p.read_text(encoding='utf8'))
 except Exception as e:errors.append(dict(file=p.name,error=str(e)));continue
 for s in d.get('services',[]):services.append(dict(source=p.name,**s))
 for job in d.get('jobs',[]):
  for cmd in job.get('cmds',[]):
   if any(x in cmd for x in ('mount','format','init_global_key','insmod','load_access_token','/dev/block','watchdog')):commands.append(dict(source=p.name,job=job.get('name'),command=cmd))
out=root/'outputs/wki-donor-audit/startup-inventory.json';out.write_text(json.dumps(dict(services=services,storage_kernel_commands=commands,parse_errors=errors),ensure_ascii=False,indent=2),encoding='utf8')
print('Services',len(services),'storage/kernel commands',len(commands),'parse errors',len(errors))
