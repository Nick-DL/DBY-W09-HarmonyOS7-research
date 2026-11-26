#!/usr/bin/env python3
import pathlib, struct, hashlib

stock = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/kernel-h7-port/kernel-candidate/stock/recovery-factory.img")
patched = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/kernel-h7-port/kernel-candidate/recovery-patched-kernel.img")

def hdr(p):
    d = p.read_bytes()
    assert d[:8] == b"ANDROID!", d[:8]
    (kernel_size, kernel_addr, ramdisk_size, ramdisk_addr, second_size, second_addr,
     tags_addr, page_size, header_version, os_version) = struct.unpack_from("<10I", d, 8)
    name = d[48:64].split(b"\x00")[0]
    cmdline = d[64:64+512].split(b"\x00")[0]
    extra = d[576:608]
    print(f"--- {p.name}: size={len(d)}")
    print(f"    kernel_size={kernel_size} kernel_addr=0x{kernel_addr:x}")
    print(f"    ramdisk_size={ramdisk_size} ramdisk_addr=0x{ramdisk_addr:x}")
    print(f"    second_size={second_size} second_addr=0x{second_addr:x}")
    print(f"    tags_addr=0x{tags_addr:x} page_size={page_size} header_version={header_version} os_version=0x{os_version:x}")
    print(f"    name={name} cmdline={cmdline[:120]!r}")
    print(f"    extra(576:608)={extra.hex()}")
    return d, kernel_size, ramdisk_size, page_size

sd, sk, sr, sp = hdr(stock)
pd, pk, pr, pp = hdr(patched)
print()
print("kernel sha stock  :", hashlib.sha256(sd[sp:sp+sk]).hexdigest()[:32])
print("kernel sha patched:", hashlib.sha256(pd[pp:pp+pk]).hexdigest()[:32])
print("ramdisk region stock  sha:", hashlib.sha256(sd[sp+sk:sp+sk+sr]).hexdigest()[:32])
print("ramdisk region patched sha:", hashlib.sha256(pd[pp+pk:pp+pk+pr]).hexdigest()[:32])
print()
print("tail stock  last-2MB sha:", hashlib.sha256(sd[-2*1024*1024:]).hexdigest()[:32])
print("tail patched last-2MB sha:", hashlib.sha256(pd[-2*1024*1024:]).hexdigest()[:32])
# find AVB magic / vbmeta occurrences
for name, d in (("stock", sd), ("patched", pd)):
    idx = []
    i = 0
    while True:
        j = d.find(b"AVB0", i)
        if j < 0: break
        idx.append(j); i = j+1
        if len(idx) > 5: break
    print(f"{name}: AVB0 offsets={idx}")
