import subprocess, pathlib, hashlib, json, gzip, struct

root = pathlib.Path(__file__).resolve().parents[1]
out = root / 'outputs' / 'baseline-20261107'
out.mkdir(parents=True, exist_ok=True)
adb = r'D:\Program Files\platform-tools\adb.exe'
def shell(command):
    return subprocess.check_output([adb, 'shell', command], timeout=60).decode('utf-8', 'replace')
queries = {
    'kernel.txt': 'uname -a; cat /proc/version; cat /proc/filesystems',
    'partitions.txt': "su -c 'ls -l /dev/block/by-name; cat /proc/partitions'",
    'fstab.txt': 'cat /vendor/etc/fstab.qcom',
    'graphics.txt': "su -c 'readlink /sys/class/drm/card0/device/driver; cat /sys/class/kgsl/kgsl-3d0/gpu_model; cat /sys/class/drm/card0-DSI-1/modes; cat /sys/class/drm/card0-DSI-1/status; ls -l /dev/dri /dev/kgsl-3d0'; wm size; wm density",
    'hardware.txt': "su -c 'cat /proc/bus/input/devices; ls /sys/bus/sdio/devices; ls /sys/bus/pci/devices'; getprop ro.hardware; getprop ro.board.platform; getprop ro.build.display.id; getprop ro.build.characteristics",
}
for name, command in queries.items():
    (out/name).write_text(shell(command), encoding='utf-8')
config = subprocess.check_output([adb, 'exec-out', 'cat /proc/config.gz'], timeout=30)
(out/'config.gz').write_bytes(config)
(out/'kernel.config').write_bytes(gzip.decompress(config))
manifest = []
for part in ('boot', 'dtbo', 'ramdisk', 'recovery_ramdisk'):
    dev = '/dev/block/by-name/' + part
    size = int(shell("su -c 'blockdev --getsize64 " + dev + "'").strip())
    path = out / (part + '.img')
    with path.open('wb') as f:
        subprocess.run([adb, 'exec-out', "su --no-pty -c 'cat " + dev + "'"], stdout=f, check=True, timeout=180)
    if path.stat().st_size != size:
        raise RuntimeError(f'{part}: size mismatch')
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    device_digest = shell("su -c 'sha256sum " + dev + "'").split()[0]
    if digest != device_digest:
        raise RuntimeError(f'{part}: hash mismatch')
    entry = dict(partition=part, size=size, sha256=digest, device_verified=True)
    header = path.read_bytes()[:4096]
    if header[:8] == b'ANDROID!':
        entry['android_header_words'] = list(struct.unpack_from('<10I', header, 8))
    manifest.append(entry)
    print(part, size, digest, flush=True)
(out/'manifest.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
print('Baseline collected. No device partitions were written.')
