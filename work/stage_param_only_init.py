import argparse
import hashlib
import pathlib
import struct

parser = argparse.ArgumentParser()
parser.add_argument('--directory', action='store_true', help='Load the donor system parameter directory')
args = parser.parse_args()

work = pathlib.Path(__file__).resolve().parent
source = work / 'loader-test-root/system/bin/init'
data = bytearray(source.read_bytes())
if hashlib.sha256(data).hexdigest() != 'a2d9c09eb841675c39086d7fb6f8769cc9be13099c50c4ed6e05eb1f59c03372':
    raise SystemExit('Unexpected donor init version')

main = 0x64c80


def bl(index, target):
    pc = main + index * 4
    return 0x94000000 | (((target - pc) // 4) & 0x3ffffff)


# Retain the donor CRT. The diagnostic main invokes only the parameter server
# setup and its event loop inside the isolated filesystem.
instructions = [
    0xd503245f,                     # bti c
    0xa9bf7bfd,                     # stp x29, x30, [sp, #-16]!
    bl(2, 0x7fa88),                # InitParamService candidate
    0x35000100,                     # cbnz w0, return
    bl(4, 0x7fe40),                # LoadSpecialParam, including workspace open
    0x10000100,                     # adr x0, policy path after code
    0x2a1f03e1,                     # mov w1, wzr
    bl(7, 0x85470),                # LoadParamsFile
    0x35000060,                     # cbnz w0, return
    bl(9, 0x7fe78),                # StartParamService, including permission labels
    0x2a1f03e0,                     # mov w0, wzr
    0xa8c17bfd,                     # return: ldp x29, x30, [sp], #16
    0xd65f03c0,                     # ret
]
offset = main - 0x1000
struct.pack_into(f'<{len(instructions)}I', data, offset, *instructions)
path = b'/system/etc/param' if args.directory else b'/system/etc/param/samgr.para.dac'
path += b'\0'
offset += 4 * len(instructions)
data[offset:offset + len(path)] = path
out = work / 'composer-probe-root' / ('param-only-init-full' if args.directory else 'param-only-init')
out.write_bytes(data)
print(hashlib.sha256(data).hexdigest())
