#!/usr/bin/env python3
import pathlib, struct, hashlib
stock = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/kernel-h7-port/kernel-candidate/stock/recovery-factory.img").read_bytes()
patched = pathlib.Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/kernel-h7-port/kernel-candidate/recovery-patched-kernel.img").read_bytes()
for name, d in (("stock", stock), ("patched", patched)):
    (ks, ka, rs, ra, ss, sa, ta, ps, hv, osv) = struct.unpack_from("<10I", d, 8)
    k = d[ps:ps+ks]
    r = d[ps+ks:ps+ks+rs]
    print(name, "kernel_size", ks)
    print("  sha1(kernel)  =", hashlib.sha1(k).hexdigest())
    print("  sha256(kernel)=", hashlib.sha256(k).hexdigest()[:40])
    print("  md5(kernel)   =", hashlib.md5(k).hexdigest())
    print("  sha1(ramdisk) =", hashlib.sha1(r).hexdigest())
    print("  sha256(ramdisk)=", hashlib.sha256(r).hexdigest()[:40])
    print("  header[576:640]=", d[576:640].hex())
print()
print("target digest in header:", stock[576:596].hex())
print("md5 target:", stock[576:592].hex())
