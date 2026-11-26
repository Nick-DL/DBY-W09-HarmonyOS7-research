import json
import pathlib
import posixpath
import re
import shutil
import subprocess
import sys

root = pathlib.Path(__file__).resolve().parents[1]
stage = root / 'work/composer-probe-root'
donor = root / 'work/wki-w10/W10-base'
paths = {
    'vendor': ['/lib64', '/lib64/chipsetsdk', '/lib64/passthrough/indirect'],
    'system': ['/system/lib64', '/system/lib64/platformsdk', '/system/lib64/chipset-sdk-sp',
               '/system/lib64/ndk', '/system/lib64/chipset-sdk', '/system/lib64/chipset-pub-sdk'],
}


def read_elf(partition, path):
    for _ in range(8):
        result = subprocess.run(['dump.erofs', '--cat', '--path=' + path,
                                 str(donor / (partition + '.img'))], capture_output=True)
        data = result.stdout
        if result.returncode or not data:
            return None
        if data.startswith(b'\x7fELF'):
            return data
        if len(data) > 512:
            return None
        path = posixpath.normpath(posixpath.join(posixpath.dirname(path), data.decode().strip()))
        if partition == 'system' and path.startswith('/lib/'):
            path = '/system' + path
    return None


service = 'libdisplay_composer_service_1.5.z.so'
vdi = 'libdisplay_composer_vdi_impl.z.so'
pending = [service, 'libdisplay_composer_hdi_impl_1.5.z.so']
if '--render' in sys.argv:
    pending.extend(['/system/bin/render_service', '/system/bin/render_process'])
if '--samgr' in sys.argv:
    pending.append('/system/bin/samgr')
if '--param-server' in sys.argv:
    pending.extend(['/system/bin/init', '/system/lib64/libparaperm_checker.z.so'])
if '--input' in sys.argv:
    pending.extend(['/system/bin/sa_main', 'libmmi-server.z.so'])
    profile = '/system/profile/multimodalinput.json'
    data = subprocess.check_output(['dump.erofs', '--cat', '--path=' + profile,
                                    str(donor / 'system.img')])
    parsed = json.loads(data)
    if not any(ability['name'] == 3101 and ability['libpath'] == 'libmmi-server.z.so'
               for ability in parsed['systemability']):
        raise SystemExit('Unexpected donor input profile')
    destination = stage / profile.lstrip('/')
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_bytes(data)
    configs = ['/system/etc/mmi_device_config.ini']
    configs += ['/system/etc/multimodalinput/' + name for name in (
        'ability_launch_config.json', 'exclude_keys_config.json',
        'white_list_config.json', 'mouse_icons.dat')]
    for config in configs:
        result = subprocess.run(['dump.erofs', '--cat', '--path=' + config,
                                 str(donor / 'system.img')], capture_output=True)
        if result.returncode or not result.stdout:
            print('Input config not extracted:', config)
            continue
        destination = stage / config.lstrip('/')
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(result.stdout)
records = {}
while pending:
    name = pending.pop(0)
    if name in records:
        continue
    candidates = [('system', name)] if name.startswith('/') else (
        (part, directory + '/' + name) for part, dirs in paths.items() for directory in dirs)
    for partition, path in candidates:
        data = read_elf(partition, path)
        if data:
            break
    else:
        raise SystemExit('Unresolved: ' + name)
    destination = (stage / name.lstrip('/')) if name.startswith('/') else (
        stage / ('vendor/lib64' if name in (service, vdi) else 'lib64') / name)
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_bytes(data)
    dynamic = subprocess.check_output(['llvm-readelf', '-d', destination], text=True)
    needed = re.findall(r'Shared library: \[(.*?)\]', dynamic)
    records[name] = {'partition': partition, 'path': path, 'dependencies': needed}
    pending.extend(needed)

(stage / 'lib').mkdir(exist_ok=True)
shutil.copyfile(root / 'work/graphics-vdi/prototype/build' / vdi,
                stage / 'vendor/lib64' / vdi)
shutil.copyfile(root / 'work/loader-test-root/lib/ld-musl-aarch64.so.1',
                stage / 'lib/ld-musl-aarch64.so.1')
(stage / 'manifest.json').write_text(json.dumps(records, indent=2))
print('Staged', len(records), 'donor ELFs')
