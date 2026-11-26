#!/usr/bin/env python3
"""Build a control recovery.img: stock bytes with a single header byte changed.
Used to test whether the bootloader rejects modified recovery images."""
import pathlib, struct, hashlib, sys
pkg = pathlib.Path('/mnt/d/MatePad11/DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW/images/recovery.img')
out = pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-control/recovery-control-headerflip.img')
b = bytearray(pkg.read_bytes())
assert b[:8] == b'ANDROID!'
print('stock sha', hashlib.sha256(bytes(b)).hexdigest(), 'size', len(b))
# header name field is at offset 48..64; flip one byte
before = b[48]
b[48] = 0x58 if before != 0x58 else 0x59
print(f'name[0] {before:#x} -> {b[48]:#x}')
out.parent.mkdir(parents=True, exist_ok=True)
out.write_bytes(bytes(b))
print('control sha', hashlib.sha256(bytes(b)).hexdigest(), 'size', len(b))
