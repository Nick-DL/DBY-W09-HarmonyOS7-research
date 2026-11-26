import pathlib,urllib.request,concurrent.futures,json,xml.etree.ElementTree as ET,subprocess,sys
root=pathlib.Path(__file__).resolve().parents[1]
out=root/'outputs/wki-donor-audit';out.mkdir(exist_ok=True)
items={
'W10-base':'56/v3/_cSk2f1BT-mXkb2ffnKPng',
'W10-cust':'05/v3/AK-bywOPRfyVr4JZtsY-vg',
'W10-preload':'64/v3/PNwiBXuoTdCeYYFvOpPTDA',
'W00-base':'fe/v3/K0BAHv1tRiGk0ALcREY2Mg',
'W00-cust':'a9/v3/6meH94E1RymRezZoT9rceA',
'W00-preload':'6f/v3/63e1F9UUSO2Ek1LO-AAXWg'}
prefix='https://update.dbankcdn.com/download/data/pub_13/HWHOTA_hota_900_9/'
def fetch(item):
 name,part=item;url=prefix+part+'/full/filelist.xml'
 try:
  with urllib.request.urlopen(url,timeout=40) as r: data=r.read(1024*1024)
  ET.fromstring(data)
  (out/(name+'-filelist.xml')).write_bytes(data)
  return dict(name=name,url=url,xml=data.decode('utf-8','replace'))
 except Exception as e:return dict(name=name,url=url,error=str(e))
with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool: results=list(pool.map(fetch,items.items()))
(out/'filelists.json').write_text(json.dumps(results,ensure_ascii=False,indent=2),encoding='utf-8')
for r in results: print(json.dumps(r,ensure_ascii=False),flush=True)
