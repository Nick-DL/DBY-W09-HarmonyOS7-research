from pathlib import Path
import hashlib
root = Path(r"/mnt/d/MatePad11/HarmonyOS7-DBY-W09")
src = root/"work/composer-probe-root/lib64/librender_service.z.so"
out = root/"work/h7-render-init-probe.so"
data = bytearray(src.read_bytes())
off = 0x5c2b18 - 0x1000
orig = bytes(data[off:off+4])
print("orig", orig.hex())
data[off:off+4] = bytes.fromhex("000020d4")
out.write_bytes(data)
print("sha", hashlib.sha256(data).hexdigest())