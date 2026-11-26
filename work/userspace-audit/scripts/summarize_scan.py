#!/usr/bin/env python3
"""Summarise per-ELF scan JSON: dev paths, ioctl requests, syscall() call sites, direct svc."""
import os, json, glob

D = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/syscall"
want = [
 "system__bin__init", "system__bin__hdf_devmgr", "system__bin__samgr", "system__bin__appspawn",
 "system__bin__ueventd", "system__bin__key_enable",
 "system__lib__ld-musl-aarch64.so.1",
 "system__lib64__platformsdk__libipc_single.z.so", "system__lib64__libipc.dylib.so",
 "system__lib64__libdbinder.z.so",
 "system__lib64__chipset-sdk-sp__libhdf_host.z.so",
 "system__lib64__chipset-sdk-sp__libhdf_ipc_adapter.z.so",
 "system__lib64__chipset-sdk-sp__libhdf_utils.z.so",
 "system__lib64__chipset-sdk-sp__libhdi_base.z.so",
 "system__lib64__chipset-sdk-sp__libaccesstoken_compat_sdk.z.so",
 "system__lib64__platformsdk__libtokenid_sdk.z.so",
 "system__lib64__libhdf_platform.z.so",
 "system__lib64__libdisplay_composer_hdi_impl_1.5.z.so",
 "system__lib64__libdisplay_composer_proxy_1.5.z.so",
 "system__lib64__libcomposer.z.so",
 "system__lib64__libInputDevice.z.so",
 "system__lib64__libinput_proxy_1.0.z.so",
 "vendor__lib64__libdisplay_composer_vdi_impl.z.so",
 "vendor__lib64__libdisplay_composer_stub_1.5.z.so",
 "vendor__lib64__libdisplay_composer_driver_1.0.z.so",
 "vendor__lib64__libhwdisplay_driver.z.so",
 "vendor__lib64__libcomposer_buffer_cache.z.so",
 "vendor__lib64__libdisplay_composer_service_1.5.z.so",
 "vendor__lib64__libhdi_input_udriver.z.so",
 "vendor__lib64__libhw_touchscreen.default.so",
 "vendor__bin__hdf_devhost",
 "system__lib64__libfsverity_utils.z.so",
 "system__lib64__libcode_sign_utils.z.so",
 "system__lib64__libkey_enable.z.so",
 "system__lib64__libseccomp.z.so",
]
for name in want:
    p = os.path.join(D, name + ".json")
    if not os.path.exists(p):
        print(f"\n##### {name}: MISSING JSON")
        continue
    j = json.load(open(p))
    print(f"\n##### {j['file'].split('/elf/')[-1]}  size={j['size']}")
    print("  syscalls:", ",".join(f"{k}x{v['count']}" for k, v in j["syscalls"].items()) or "-")
    print("  dyn_svc:", j["dynamic_svc"]["count"], " unknown_svc:", j["unknown_svc"])
    if j["syscall_fn_call_sites"]:
        print("  syscall() const sites:", "; ".join(f"{k}x{v['count']}" for k, v in j["syscall_fn_call_sites"].items()))
    if j["ioctl_requests"]:
        print("  ioctl reqs:", "; ".join(f"{k}x{v['count']}" for k, v in list(j["ioctl_requests"].items())[:20]))
    devs = [d for d in j["dev_paths"] if d.startswith("/dev/")]
    if devs:
        print("  /dev paths:", " ".join(devs[:40]))
