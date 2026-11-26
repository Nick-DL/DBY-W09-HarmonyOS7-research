from pathlib import Path
import hashlib
root = Path(r"/mnt/d/MatePad11/HarmonyOS7-DBY-W09")
src = root/"work/composer-probe-root/lib64/librender_service.z.so"
out = root/"work/h7-render-create-node-probe.so"
data = bytearray(src.read_bytes())
for va in (0x57a9bc, 0x565ac8):
    off = va - 0x1000
    orig = bytes(data[off:off+4])
    assert orig == bytes.fromhex("7f2303d5"), (hex(va), orig.hex())
    data[off:off+4] = bytes.fromhex("000020d4")
out.write_bytes(data)
print("out_sha", hashlib.sha256(data).hexdigest())