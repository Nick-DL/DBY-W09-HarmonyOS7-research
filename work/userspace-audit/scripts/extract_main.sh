#!/bin/bash
# Mount donor EROFS images read-only (WSL loop) and extract targeted evidence.
set -u
BASE=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
WORK=/var/tmp/h7-abi-audit
EV=$WORK/evidence
ELF=$WORK/elf
LOG=$WORK/extract.log
: > "$LOG"
mkdir -p "$EV/listings" "$ELF" "$WORK/mnt-system" "$WORK/mnt-vendor" "$WORK/mnt-chip_prod" "$WORK/mnt-sys_prod"

mount_ro() { # img mnt
  if mountpoint -q "$2"; then echo "[mounted] $2" | tee -a "$LOG"; return 0; fi
  if mount -t erofs -o loop,ro "$1" "$2" 2>>"$LOG"; then echo "[ok] mount $1 -> $2" | tee -a "$LOG"; else echo "[FAIL] mount $1" | tee -a "$LOG"; fi
}
mount_ro "$BASE/system.img" "$WORK/mnt-system"
mount_ro "$BASE/vendor.img" "$WORK/mnt-vendor"
mount_ro "$BASE/chip_prod.img" "$WORK/mnt-chip_prod"
mount_ro "$BASE/sys_prod.img" "$WORK/mnt-sys_prod"

dump_tree() { # rootdir label
  local root=$1 label=$2
  ( cd "$root" && find . -xdev \( -type f -o -type l -o -type d \) 2>/dev/null | sed 's/^\.\///' | while read -r p; do
      if [ -L "$p" ]; then echo "LNK  $p -> $(readlink "$p")";
      elif [ -d "$p" ]; then echo "DIR  $p";
      else echo "FILE $(stat -c '%s %a %U %G' "$p") $p"; fi
    done ) > "$EV/listings/$label-full.txt" 2>/dev/null
  echo "[list] $label $(wc -l < "$EV/listings/$label-full.txt")" | tee -a "$LOG"
}
dump_tree "$WORK/mnt-system" system
dump_tree "$WORK/mnt-vendor" vendor
dump_tree "$WORK/mnt-chip_prod" chip_prod
dump_tree "$WORK/mnt-sys_prod" sys_prod

copyfile() { # src dst-relative
  local s=$1 d=$2
  if [ -e "$s" ]; then
    mkdir -p "$(dirname "$ELF/$d")"
    cp -f "$s" "$ELF/$d"
    echo "[cp] $d $(stat -c %s "$ELF/$d")" | tee -a "$LOG"
  else
    echo "[MISS] $s" | tee -a "$LOG"
  fi
}
S=$WORK/mnt-system
V=$WORK/mnt-vendor
C=$WORK/mnt-chip_prod
P=$WORK/mnt-sys_prod
copyfile "$S/system/bin/init"                        system/bin/init
copyfile "$S/system/bin/hdf_devmgr"                  system/bin/hdf_devmgr
copyfile "$S/system/bin/samgr"                       system/bin/samgr
copyfile "$S/system/bin/ueventd"                     system/bin/ueventd
copyfile "$S/system/bin/appspawn"                    system/bin/appspawn
copyfile "$S/system/bin/sa_main"                     system/bin/sa_main
copyfile "$S/system/bin/hdcd"                        system/bin/hdcd
copyfile "$S/system/bin/watchdog_service"            system/bin/watchdog_service
copyfile "$S/system/lib/ld-musl-aarch64.so.1"        system/lib/ld-musl-aarch64.so.1
copyfile "$S/system/lib64/platformsdk/libipc_single.z.so"   system/lib64/platformsdk/libipc_single.z.so
copyfile "$S/system/lib64/libipc.dylib.so"           system/lib64/libipc.dylib.so
copyfile "$S/system/lib64/libdbinder.z.so"           system/lib64/libdbinder.z.so
copyfile "$S/system/lib64/libhdf_platform.z.so"      system/lib64/libhdf_platform.z.so
for f in libconfigpolicy_util.z.so libhisysevent.z.so libselinux.z.so libbegetutil.z.so libc++.so \
         libclang_rt.ubsan_minimal.so libsec_shared.z.so libsystemparam.z.so libhitracechain.so \
         libpcre2.z.so libcjson.z.so libhilog_encode.so; do
  copyfile "$S/system/lib64/chipset-sdk-sp/$f" "system/lib64/chipset-sdk-sp/$f"
done
for f in libhilog.so librestorecon.z.so libsandboxlog.so; do
  copyfile "$S/system/lib64/platformsdk/$f" "system/lib64/platformsdk/$f"
done
copyfile "$S/system/lib64/libhilog_inner.so"         system/lib64/libhilog_inner.so
copyfile "$S/system/lib64/libdisplay_composer_hdi_impl_1.5.z.so" system/lib64/libdisplay_composer_hdi_impl_1.5.z.so
copyfile "$S/system/lib64/libcomposer.z.so"          system/lib64/libcomposer.z.so
copyfile "$S/system/lib64/libinput_proxy_1.0.z.so"   system/lib64/libinput_proxy_1.0.z.so
copyfile "$S/system/lib64/libInputDevice.z.so"       system/lib64/libInputDevice.z.so
copyfile "$S/system/lib64/libbinder_ndk.z.so"        system/lib64/libbinder_ndk.z.so
copyfile "$S/system/etc/init.cfg"                    system/etc/init.cfg
copyfile "$S/system/etc/ld-musl-namespace-aarch64.ini" system/etc/ld-musl-namespace-aarch64.ini
copyfile "$S/system/etc/ueventd.rc"                  system/etc/ueventd.rc
copyfile "$S/system/build.para"                      system/build.para
# vendor
copyfile "$V/bin/hdf_devmgr"                         vendor/bin/hdf_devmgr
copyfile "$V/etc/fstab.KirinT93B"                    vendor/etc/fstab.KirinT93B
copyfile "$V/etc/init.KirinT93B.cfg"                 vendor/etc/init.KirinT93B.cfg
copyfile "$V/lib64/libhw_touchscreen.default.so"     vendor/lib64/libhw_touchscreen.default.so
copyfile "$V/lib64/libhdi_input_udriver.z.so"        vendor/lib64/libhdi_input_udriver.z.so
copyfile "$V/lib64/libdisplay_composer_driver_1.0.z.so" vendor/lib64/libdisplay_composer_driver_1.0.z.so
copyfile "$V/lib64/libhwdisplay_driver.z.so"         vendor/lib64/libhwdisplay_driver.z.so
copyfile "$V/lib64/libcomposer_buffer_cache.z.so"    vendor/lib64/libcomposer_buffer_cache.z.so
copyfile "$V/lib64/libdisplay_composer_service_1.5.z.so" vendor/lib64/libdisplay_composer_service_1.5.z.so
echo "=== DONE ==="
df -h "$WORK" | tail -1
