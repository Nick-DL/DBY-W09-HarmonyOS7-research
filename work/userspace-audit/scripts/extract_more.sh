#!/bin/bash
# Extract additional HDF/graphic/input/security ELFs and config trees from donor images.
set -u
BASE=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
W=/var/tmp/h7-abi-audit
ELF=$W/elf
mkdir -p "$ELF" "$W/mnt-system" "$W/mnt-vendor" "$W/mnt-chip_prod" "$W/mnt-sys_prod"
mount_ro() { if mountpoint -q "$2"; then return 0; fi; mount -t erofs -o loop,ro "$1" "$2" 2>/dev/null; }
mount_ro "$BASE/system.img" "$W/mnt-system"
mount_ro "$BASE/vendor.img" "$W/mnt-vendor"
S=$W/mnt-system; V=$W/mnt-vendor
copyfile() { local s=$1 d=$2; if [ -e "$s" ]; then mkdir -p "$(dirname "$ELF/$d")"; cp -fL "$s" "$ELF/$d"; echo "[cp] $d $(stat -c %s "$ELF/$d")"; else echo "[MISS] $s"; fi; }
echo "=== system extras ==="
copyfile "$S/system/lib64/chipset-sdk-sp/libhdf_host.z.so"   system/lib64/chipset-sdk-sp/libhdf_host.z.so
copyfile "$S/system/lib64/chipset-sdk-sp/libhdf_ipc_adapter.z.so" system/lib64/chipset-sdk-sp/libhdf_ipc_adapter.z.so
copyfile "$S/system/lib64/chipset-sdk-sp/libhdf_utils.z.so"  system/lib64/chipset-sdk-sp/libhdf_utils.z.so
copyfile "$S/system/lib64/chipset-sdk-sp/libhdi_base.z.so"   system/lib64/chipset-sdk-sp/libhdi_base.z.so
copyfile "$S/system/lib64/chipset-sdk-sp/libaccesstoken_compat_sdk.z.so" system/lib64/chipset-sdk-sp/libaccesstoken_compat_sdk.z.so
copyfile "$S/system/lib64/platformsdk/libtokenid_sdk.z.so"   system/lib64/platformsdk/libtokenid_sdk.z.so
copyfile "$S/system/lib64/libfsverity_utils.z.so"            system/lib64/libfsverity_utils.z.so
copyfile "$S/system/lib64/libcode_sign_utils.z.so"           system/lib64/libcode_sign_utils.z.so
copyfile "$S/system/lib64/libkey_enable.z.so"                system/lib64/libkey_enable.z.so
copyfile "$S/system/lib64/libseccomp.z.so"                   system/lib64/libseccomp.z.so
copyfile "$S/system/lib64/libdisplay_composer_hdi_impl_1.0.z.so" system/lib64/libdisplay_composer_hdi_impl_1.0.z.so
copyfile "$S/system/lib64/libdisplay_composer_proxy_1.5.z.so" system/lib64/libdisplay_composer_proxy_1.5.z.so
copyfile "$S/system/lib64/libhisysevent_c_wrapper.so"        system/lib64/libhisysevent_c_wrapper.so
copyfile "$S/system/bin/key_enable"                          system/bin/key_enable
copyfile "$S/system/bin/ueventd"                             system/bin/ueventd
copyfile "$S/system/etc/ueventd.config"                      system/etc/ueventd.config
copyfile "$S/system/etc/hdfconfig/hdf_pnp.cfg"               system/etc/hdfconfig/hdf_pnp.cfg
echo "=== vendor extras ==="
copyfile "$V/bin/hdf_devhost"                                vendor/bin/hdf_devhost
copyfile "$V/lib64/libdisplay_composer_vdi_impl.z.so"        vendor/lib64/libdisplay_composer_vdi_impl.z.so
copyfile "$V/lib64/libdisplay_composer_stub_1.5.z.so"        vendor/lib64/libdisplay_composer_stub_1.5.z.so
copyfile "$V/lib64/passthrough/indirect/libhdi_input.z.so"   vendor/lib64/passthrough/indirect/libhdi_input.z.so
copyfile "$V/etc/hdfconfig/hdf_default.hcb"                  vendor/etc/hdfconfig/hdf_default.hcb
copyfile "$V/etc/hdfconfig/camera_host_config.hcb"           vendor/etc/hdfconfig/camera_host_config.hcb
copyfile "$V/lib64/libhdf_display_default.so"                vendor/lib64/libhdf_display_default.so
echo "=== config trees ==="
rm -rf "$W/cfg"
mkdir -p "$W/cfg"
cp -a "$S/system/etc/init" "$W/cfg/system-etc-init"
cp -a "$S/system/etc/hdfconfig" "$W/cfg/system-etc-hdfconfig"
cp -a "$S/system/etc/selinux" "$W/cfg/system-etc-selinux" 2>/dev/null
cp -a "$S/system/etc/param" "$W/cfg/system-etc-param" 2>/dev/null
cp -a "$V/etc/init" "$W/cfg/vendor-etc-init"
cp -a "$V/etc/hdfconfig" "$W/cfg/vendor-etc-hdfconfig"
cp -a "$V/etc/param" "$W/cfg/vendor-etc-param" 2>/dev/null
cp -a "$V/etc/selinux" "$W/cfg/vendor-etc-selinux" 2>/dev/null
cp -a "$V/etc/ueventd.rc" "$W/cfg/vendor-etc-ueventd.rc" 2>/dev/null
cp -a "$V/etc/fstab.KirinT93B" "$W/cfg/" 2>/dev/null
cp -a "$S/system/etc/ueventd.config" "$W/cfg/" 2>/dev/null
echo "=== hdf devhost cfg inventory ==="
ls -la "$W/cfg/vendor-etc-init/hdf_devhost" 2>/dev/null | head -80
echo "=== selinux dir ==="
find "$W/cfg/system-etc-selinux" -maxdepth 3 -type f 2>/dev/null | head -40
echo "=== du ==="
du -sh "$W/cfg"
