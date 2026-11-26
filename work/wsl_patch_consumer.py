from pathlib import Path
import hashlib
root = Path(r"/mnt/d/MatePad11/HarmonyOS7-DBY-W09")
src = root/"work/composer-probe-root/lib64/libsurface.z.so"
out = root/"work/h7-surface-consumer-loop.so"
data = bytearray(src.read_bytes())
off = 0x6bc68 - 0x1000
print("orig", data[off:off+4].hex())
data[off:off+4] = bytes.fromhex("00000014")
out.write_bytes(data)
print("sha", hashlib.sha256(data).hexdigest())