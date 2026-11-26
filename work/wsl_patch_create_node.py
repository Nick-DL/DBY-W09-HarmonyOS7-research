from pathlib import Path
import hashlib, json
root = Path(r"/mnt/d/MatePad11/HarmonyOS7-DBY-W09")
src = root/"work/composer-probe-root/lib64/librender_service.z.so"
out = root/"work/h7-render-create-node-probe.so"
data = bytearray(src.read_bytes())
off = 0x565ac8 - 0x1000
orig = bytes(data[off:off+4])
assert orig == bytes.fromhex("7f2303d5"), orig.hex()
data[off:off+4] = bytes.fromhex("000020d4")
out.write_bytes(data)
print("orig", orig.hex(), "out_sha", hashlib.sha256(data).hexdigest())