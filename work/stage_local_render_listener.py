import hashlib
import pathlib
import sys

stage = pathlib.Path(__file__).resolve().parent / 'composer-probe-root/lib64'
source = stage / 'librender_service.z.so'
binary = bytearray(source.read_bytes())
if hashlib.sha256(binary).hexdigest() != '63d8e82fa8455fe6288d8b6f5e1db8894f9c2498406bbec5086836e69c480113':
    raise SystemExit('Unexpected WKI RenderService build')

# In the local-composer experiment the optional remote death notification
# returns false. Continue screen initialization with the remaining callbacks.
offset = 0x5d4978
if binary[offset:offset + 4] != bytes.fromhex('80030035'):
    raise SystemExit('Unexpected death-listener status branch')
binary[offset:offset + 4] = bytes.fromhex('1f2003d5')
name = 'local-librender_service.z.so'
checks = {
    '--trace-event': (0x5d4990, '40080035'),
    '--trace-idle': (0x5d49a8, 'e00c0035'),
    '--trace-samgr': (0x5c1eac, '00080036'),
    '--trace-samgr-ready': (0x5c2c4c, 'a0070035'),
}
for flag, (offset, old) in checks.items():
    if flag not in sys.argv:
        continue
    if binary[offset:offset + 4] != bytes.fromhex(old):
        raise SystemExit('Unexpected callback status branch')
    binary[offset:offset + 4] = bytes.fromhex('000020d4')
    name = flag[2:] + '-' + name
    break
(stage / name).write_bytes(binary)
