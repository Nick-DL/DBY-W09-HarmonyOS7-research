from pathlib import Path
import hashlib, sys
root = Path(r"/mnt/d/MatePad11/HarmonyOS7-DBY-W09")
src = root/"work/composer-probe-root/lib64/librender_service.z.so"
va = int(sys.argv[1], 16)
out = Path(sys.argv[2])
data = bytearray(src.read_bytes())
off = va - 0x1000
orig = bytes(data[off:off+4])
print("orig", orig.hex())
data[off:off+4] = bytes.fromhex("00000014")  # b .
out.write_bytes(data)
print("sha", hashlib.sha256(data).hexdigest())