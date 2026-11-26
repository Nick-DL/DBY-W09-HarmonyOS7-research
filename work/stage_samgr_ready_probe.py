import hashlib
import pathlib

stage = pathlib.Path(__file__).resolve().parent / 'composer-probe-root'
data = bytearray((stage / 'system/bin/samgr').read_bytes())
if hashlib.sha256(data).hexdigest() != '7474a2bfa07e99e19ee5ce5f0192c5465111db7bb19f6edec3aac3a999dd1b2c':
    raise SystemExit('Unexpected donor SAMgr build')
offset = 0x52500
if data[offset:offset + 4] != bytes.fromhex('28feff90'):
    raise SystemExit('Unexpected instruction after SetParameter')
data[offset:offset + 4] = bytes.fromhex('000020d4')
(stage / 'samgr-ready-probe').write_bytes(data)
