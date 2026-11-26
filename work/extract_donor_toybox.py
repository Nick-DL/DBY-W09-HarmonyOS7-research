import pathlib,subprocess
root=pathlib.Path(__file__).resolve().parents[1]
data=subprocess.run(['dump.erofs','--cat','--path=/system/bin/toybox',str(root/'work/wki-w10/W10-base/system.img')],check=True,capture_output=True).stdout
assert data.startswith(b'\x7fELF')
target=root/'work/donor_toybox';target.write_bytes(data)
crypto=subprocess.run(['dump.erofs','--cat','--path=/system/lib64/chipset-sdk-sp/libcrypto_openssl.z.so',str(root/'work/wki-w10/W10-base/system.img')],check=True,capture_output=True).stdout
assert crypto.startswith(b'\x7fELF')
(root/'work/libcrypto_openssl.z.so').write_bytes(crypto)
print(subprocess.run(['llvm-readelf','-d','-l',str(target)],check=True,capture_output=True,text=True).stdout)
