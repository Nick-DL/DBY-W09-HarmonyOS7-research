import hashlib
import json
import pathlib
import subprocess

root = pathlib.Path(__file__).resolve().parents[1]
images = root / 'work/wki-w10/W10-base'
stage = root / 'work/render-config-root'
paths = [f'/system/variant/{kind}/base/etc/graphic/graphic_config.xml'
         for kind in ('phone', 'tablet', 'pc', 'watch', 'tv', 'car', 'smarthomehost')]
paths += ['/sys_prod/etc/window/resources/display_manager_config.xml',
          '/sys_prod/etc/graphic/hgm_policy_config.xml',
          '/sys_prod/etc/graphic/graphic_config.xml']
records = {}
for path in paths:
    partition = path.split('/')[1]
    image_path = path if partition == 'system' else path.removeprefix('/sys_prod')
    result = subprocess.run(['dump.erofs', '--cat', '--path=' + image_path,
                             str(images / (partition + '.img'))], capture_output=True)
    data = result.stdout
    if result.returncode or not data.lstrip().startswith(b'<'):
        records[path] = {'available': False}
        continue
    dest = stage / path.lstrip('/')
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_bytes(data)
    records[path] = {'available': True, 'sha256': hashlib.sha256(data).hexdigest()}
stage.mkdir(exist_ok=True)
(stage / 'render-config-manifest.json').write_text(json.dumps(records, indent=2))
print(json.dumps(records, indent=2))
