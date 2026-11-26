import pathlib,subprocess,json
root=pathlib.Path(__file__).resolve().parents[1];base=root/'work/wki-w10/W10-base';out=root/'outputs/wki-donor-audit/filesystem';out.mkdir(exist_ok=True)
def run(args):return subprocess.run(['dump.erofs',*args],capture_output=True)
for image in ('system','sys_prod','vendor','chip_prod'):
 path=str(base/(image+'.img'))
 for tag,args in [('superblock',['-s',path]),('root',['--ls','--path=/',path])]:
  r=run(args);(out/(image+'-'+tag+'.txt')).write_bytes(r.stdout+r.stderr)
 paths={'system':['/system','/system/bin','/system/lib64','/system/etc','/system/etc/init','/system/etc/param'], 'sys_prod':['/etc','/etc/init','/etc/param'], 'vendor':['/etc','/etc/init','/etc/hdfconfig','/lib64'], 'chip_prod':['/etc','/etc/init','/etc/param']}[image]
 for p in paths:
  r=run(['--ls','--path='+p,path]);(out/(image+p.replace('/','_')+'-listing.txt')).write_bytes(r.stdout+r.stderr)
 print(image,'inspected',flush=True)
