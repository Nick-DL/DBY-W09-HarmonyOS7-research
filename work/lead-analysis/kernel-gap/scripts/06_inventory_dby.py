#!/usr/bin/env python3
"""Inventory the running DBY HarmonyOS 4.3 kernel (4.19.157) and the DBY 4.0
source tree against the interfaces H7 userspace may need.

Inputs (all read-only):
  outputs/baseline-20261107/kernel.config   # device /proc/config.gz
  work/current-kallsyms.txt                 # device /proc/kallsyms (names only)
  /var/tmp/matepad11-kernel4-reference      # DBY 4.0 source snapshot
  outputs/baseline-20261107/{kernel,graphics,hardware,fstab}.txt  # device reads
Output: work/lead-analysis/kernel-gap/data/dby-kernel-facts.json + summary text.
"""
import json
import os
import re
from pathlib import Path

ROOT = Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09')
BASE = ROOT / 'outputs/baseline-20261107'
SRC = Path('/var/tmp/matepad11-kernel4-reference')
OUT = ROOT / 'work/lead-analysis/kernel-gap/data'
OUT.mkdir(parents=True, exist_ok=True)


def parse_config(p):
    d = {}
    for ln in Path(p).read_text(errors='replace').splitlines():
        if ln.startswith('CONFIG_') and '=' in ln:
            k, v = ln.split('=', 1)
            d[k] = v
        elif ln.startswith('# CONFIG_') and ln.endswith(' is not set'):
            d[ln[2:-11]] = 'n'
    return d


def load_kallsyms(p):
    names = set()
    for ln in Path(p).read_text(errors='replace').splitlines():
        parts = ln.split()
        if len(parts) >= 3:
            names.add(parts[2])
    return names


CFG = parse_config(BASE / 'kernel.config')
SYMS = load_kallsyms(ROOT / 'work/current-kallsyms.txt')


def cfg(*names):
    return {n: CFG.get(n, 'ABSENT') for n in names}


def syms(*patterns):
    hits = {}
    for pat in patterns:
        rx = re.compile(pat)
        found = sorted(n for n in SYMS if rx.search(n))
        hits[pat] = found[:12]
        hits[pat + '#count'] = len(found)
    return hits


def src_glob(*patterns):
    hits = {}
    for pat in patterns:
        found = sorted(str(p.relative_to(SRC)) for p in SRC.glob(pat))
        hits[pat] = found[:12]
    return hits


def text(p):
    try:
        return (BASE / p).read_text(errors='replace')
    except OSError:
        return ''


SUBSYS = {
    'binder': dict(
        config=cfg('CONFIG_ANDROID', 'CONFIG_ANDROID_BINDER_IPC', 'CONFIG_ANDROID_BINDERFS',
                   'CONFIG_ANDROID_BINDER_DEVICES'),
        symbols=syms(r'binder_devices_param$', r'binderfs_init$', r'binder_ioctl$',
                     r'binder_init$', r'binderfs_binder_device_create$'),
        source=src_glob('drivers/android/binder*.c', 'drivers/android/Kconfig'),
    ),
    'selinux': dict(
        config=cfg('CONFIG_SECURITY_SELINUX', 'CONFIG_SECURITY_SELINUX_BOOTPARAM',
                   'CONFIG_SECURITY'),
        symbols=syms(r'selinux_fs$', r'selinux_init$', r'selinux_nlmsg_lookup$',
                     r'init_sel_fs$', r'selinux_complete_init$'),
        source=src_glob('security/selinux/*.c', 'security/selinux/*/*.c'),
    ),
    'cgroup': dict(
        config=cfg('CONFIG_CGROUPS', 'CONFIG_CGROUP_SCHED', 'CONFIG_MEMCG', 'CONFIG_CGROUP_FREEZER',
                   'CONFIG_CGROUP_PIDS', 'CONFIG_CGROUP_BPF', 'CONFIG_CGROUP_DEVICE',
                   'CONFIG_CPUSETS', 'CONFIG_BLK_CGROUP', 'CONFIG_CGROUP_CPUACCT'),
        symbols=syms(r'^cgroup_init$', r'^cgroup_pidlist_', r'^css_set_', r'^cgroup_mkdir$',
                     r'^cgroup2_'),
        source=src_glob('kernel/cgroup/*.c'),
    ),
    'ns': dict(
        config=cfg('CONFIG_NAMESPACES', 'CONFIG_PID_NS', 'CONFIG_USER_NS', 'CONFIG_NET_NS',
                   'CONFIG_UTS_NS', 'CONFIG_IPC_NS', 'CONFIG_MNT_NS'),
        symbols=syms(r'^pid_ns', r'^copy_namespaces$', r'^create_user_ns$', r'^mntns_'),
        source=src_glob('kernel/pid_namespace.c', 'kernel/user_namespace.c', 'kernel/nsproxy.c'),
    ),
    'memfd_pidfd': dict(
        config=cfg('CONFIG_MEMFD_CREATE', 'CONFIG_EPOLL', 'CONFIG_EVENTFD', 'CONFIG_TIMERFD',
                   'CONFIG_SIGNALFD'),
        symbols=syms(r'__arm64_sys_memfd_create', r'__arm64_sys_pidfd_open',
                     r'__arm64_sys_pidfd_send_signal', r'__arm64_sys_clone3',
                     r'__arm64_sys_openat2', r'__arm64_sys_faccessat2'),
        source=src_glob('mm/memfd.c', 'include/uapi/asm-generic/unistd.h'),
    ),
    'dmabuf': dict(
        config=cfg('CONFIG_DMA_SHARED_BUFFER', 'CONFIG_DMABUF_HEAPS', 'CONFIG_DMABUF_HEAPS_SYSTEM'),
        symbols=syms(r'^dma_buf_', r'^dma_heap_', r'^system_heap_'),
        source=src_glob('drivers/dma-buf/*', 'drivers/dma-buf/*/*'),
    ),
    'ion': dict(
        config=cfg('CONFIG_ION', 'CONFIG_ION_SYSTEM_HEAP', 'CONFIG_ION_CMA_HEAP',
                   'CONFIG_ION_CARVEOUT_HEAP', 'CONFIG_ION_CHUNK_HEAP'),
        symbols=syms(r'^ion_device_create$', r'^ion_alloc$', r'^msm_ion_'),
        source=src_glob('drivers/staging/android/ion/*', 'drivers/staging/android/ion/*/*',
                        'drivers/gpu/msm/*ion*', 'techpack/*/*ion*'),
    ),
    'kgsl': dict(
        config=cfg('CONFIG_QCOM_KGSL', 'CONFIG_QCOM_KGSL_DEV', 'CONFIG_QCOM_KGSL_SORTED_CMD'),
        symbols=syms(r'^kgsl_device_', r'^kgsl_ioctl', r'^adreno_'),
        source=src_glob('drivers/gpu/msm/*.c', 'drivers/gpu/msm/*.h'),
    ),
    'drm': dict(
        config=cfg('CONFIG_DRM', 'CONFIG_DRM_MSM', 'CONFIG_DRM_PANEL', 'CONFIG_DRM_FBDEV_EMULATION'),
        symbols=syms(r'^drm_dev_init$', r'^drm_ioctl$', r'^drm_setmaster_ioctl$',
                     r'^msm_drm_init$', r'^msm_gem_', r'^sde_crtc_'),
        source=src_glob('drivers/gpu/drm/*.c', 'techpack/display/msm/*.c'),
    ),
    'input': dict(
        config=cfg('CONFIG_INPUT', 'CONFIG_INPUT_EVDEV', 'CONFIG_INPUT_FF_MEMLESS',
                   'CONFIG_INPUT_UINPUT', 'CONFIG_INPUT_MISC'),
        symbols=syms(r'^evdev_', r'^input_dev_', r'^input_register_device$', r'^uinput_'),
        source=src_glob('drivers/input/*.c', 'drivers/input/*/*.c'),
    ),
    'watchdog': dict(
        config=cfg('CONFIG_WATCHDOG', 'CONFIG_WATCHDOG_CORE', 'CONFIG_QCOM_WDT',
                   'CONFIG_QCOM_WATCHDOG_V2', 'CONFIG_MSM_WATCHDOG_V2', 'CONFIG_HW_KPWD',
                   'CONFIG_SHUTDOWN_WDT', 'CONFIG_HW_REBOOT_WDT', 'CONFIG_HUNG_TASK_USER',
                   'CONFIG_DETECT_HUNG_TASK', 'CONFIG_HWBOOTFAIL', 'CONFIG_BOOT_DETECTOR'),
        symbols=syms(r'qcom_wdt$', r'watchdog_register_device$', r'^hw_kpwd', r'^hungtask_user',
                     r'^shutdown_wdt', r'^hw_reboot_wdt', r'^boot_detector', r'^bootfail',
                     r'^panic_notifier', r'^wdt_'),
        source=src_glob('drivers/watchdog/*.c', 'drivers/platform/msm/*wdt*',
                        'drivers/hungtask/*', 'drivers/shutdown_wdt/*',
                        'drivers/huawei_platform/power/hw_kstate/*', 'kernel/panic.c'),
    ),
    'pstore': dict(
        config=cfg('CONFIG_PSTORE', 'CONFIG_PSTORE_RAM', 'CONFIG_PSTORE_CONSOLE',
                   'CONFIG_PSTORE_PMSG'),
        symbols=syms(r'^pstore_', r'^ramoops_'),
        source=src_glob('fs/pstore/*.c'),
    ),
    'wlan': dict(
        config=cfg('CONFIG_CFG80211', 'CONFIG_MAC80211', 'CONFIG_WLAN', 'CONFIG_WLAN_VENDOR_QC',
                   'CONFIG_QCA_CLD_WLAN', 'CONFIG_BCMDHD', 'CONFIG_BRCMFMAC'),
        symbols=syms(r'^cfg80211_', r'^ieee80211_', r'^wlan_', r'^wiphy_'),
        source=src_glob('net/wireless/*.c', 'drivers/staging/qcacld-*/*',
                        'drivers/net/wireless/*/*.c'),
    ),
    'fs_verity': dict(
        config=cfg('CONFIG_FS_VERITY', 'CONFIG_FS_VERITY_BUILTIN_SIGNATURES'),
        symbols=syms(r'^fsverity_', r'^fsverity_ioctl_enable$'),
        source=src_glob('fs/verity/*.c', 'fs/verity/*.h'),
    ),
    'fs_crypt': dict(
        config=cfg('CONFIG_FS_ENCRYPTION', 'CONFIG_FS_ENCRYPTION_INLINE_CRYPT',
                   'CONFIG_F2FS_FS_ENCRYPTION', 'CONFIG_EXT4_FS_ENCRYPTION'),
        symbols=syms(r'^fscrypt_', r'^ext4_ioc_set_encryption_policy$'),
        source=src_glob('fs/crypto/*.c'),
    ),
    'fs_types': dict(
        config=cfg('CONFIG_EROFS_FS', 'CONFIG_EROFS_FS_HUAWEI_EXTENSION', 'CONFIG_F2FS_FS',
                   'CONFIG_EXT4_FS', 'CONFIG_HMFS_FS', 'CONFIG_OVERLAY_FS', 'CONFIG_FUSE_FS',
                   'CONFIG_DM_VERITY', 'CONFIG_DM_VERITY_AVB', 'CONFIG_TMPFS'),
        symbols=syms(r'^erofs_', r'^f2fs_', r'^ext4_', r'^hmfs_', r'^ovl_', r'^fuse_'),
        source=src_glob('fs/erofs/*.c', 'fs/hmfs/*.c', 'fs/f2fs/*.c', 'fs/overlayfs/*.c'),
    ),
    'hvb': dict(
        config=cfg('CONFIG_HVB', 'CONFIG_HW_HVB', 'CONFIG_HUAWEI_HVB', 'CONFIG_VAB'),
        symbols=syms(r'^hvb_', r'^vab_', r'^hisi_hvb'),
        source=src_glob('drivers/huawei/*hvb*', 'drivers/huawei/*/*hvb*', 'security/hvb/*',
                        'block/*hvb*'),
    ),
    'access_tokenid': dict(
        config=cfg('CONFIG_ACCESS_TOKENID'),
        symbols=syms(r'access_tokenid', r'token_perm'),
        source=src_glob('drivers/accesstokenid/*'),
    ),
    'code_sign': dict(
        config=cfg('CONFIG_CRYPTO_ECDSA', 'CONFIG_CRYPTO_ECC', 'CONFIG_CRYPTO_ECDH'),
        symbols=syms(r'fsverity_ioctl_enable_code_sign', r'ecdsa_', r'code_sign_'),
        source=src_glob('include/linux/code_sign.h', 'crypto/ecdsa.c'),
    ),
    'dsmm': dict(
        config=cfg('CONFIG_HW_DSMM', 'CONFIG_DSMM'),
        symbols=syms(r'^dsmm_', r'proc_dsmm'),
        source=src_glob('fs/proc/*dsmm*', 'drivers/huawei/*dsmm*'),
    ),
    'adsp': dict(
        config=cfg('CONFIG_QCOM_ADSP', 'CONFIG_MSM_ADSP', 'CONFIG_RPMSG_QCOM_SMD'),
        symbols=syms(r'^adsp_', r'^adsprpc_', r'^qcom_smd_'),
        source=src_glob('drivers/rpmsg/*.c', 'drivers/char/adsprpc.c'),
    ),
    'audio': dict(
        config=cfg('CONFIG_SOUND', 'CONFIG_SND', 'CONFIG_SLIMBUS', 'CONFIG_SND_SOC'),
        symbols=syms(r'^snd_', r'^slim_', r'^swr_'),
        source=src_glob('sound/soc/*/*.c', 'sound/soc/*/*/*.c'),
    ),
    'usb_gadget': dict(
        config=cfg('CONFIG_USB_GADGET', 'CONFIG_USB_CONFIGFS', 'CONFIG_USB_CONFIGFS_F_FS',
                   'CONFIG_USB_FUNCTIONFS', 'CONFIG_USB_DWC3'),
        symbols=syms(r'^usb_gadget_', r'^functionfs', r'^ffs_'),
        source=src_glob('drivers/usb/gadget/*.c', 'drivers/usb/gadget/function/*.c'),
    ),
    'seccomp_keys': dict(
        config=cfg('CONFIG_SECCOMP', 'CONFIG_SECCOMP_FILTER', 'CONFIG_KEYS',
                   'CONFIG_PERSISTENT_KEYRINGS', 'CONFIG_KEY_DH_OPERATIONS'),
        symbols=syms(r'__arm64_sys_seccomp', r'keyctl_'),
        source=src_glob('kernel/seccomp.c', 'security/keys/*.c'),
    ),
    'namespace_fs': dict(
        config=cfg('CONFIG_DEVTMPFS', 'CONFIG_DEVPTS_MULTIPLE_INSTANCES', 'CONFIG_CONFIGFS_FS',
                   'CONFIG_PROC_FS', 'CONFIG_SYSFS', 'CONFIG_FUNCTIONFS', 'CONFIG_DEBUG_FS',
                   'CONFIG_TRACEFS', 'CONFIG_SECURITYFS'),
        symbols=syms(r'^devtmpfs_', r'^configfs_', r'^tracefs_'),
        source=src_glob('drivers/base/devtmpfs.c', 'fs/configfs/*.c', 'fs/debugfs/*.c'),
    ),
    'hw_misc': dict(
        config=cfg('CONFIG_HW_RANDOM', 'CONFIG_RTC_CLASS', 'CONFIG_THERMAL',
                   'CONFIG_QCOM_THERMAL', 'CONFIG_HW_THERMAL', 'CONFIG_HUAWEI_BATTERY',
                   'CONFIG_QPNP_POWER_ON', 'CONFIG_INPUT_QPNP_POWER_ON'),
        symbols=syms(r'^hw_random', r'^rtc_', r'^thermal_', r'^qpnp_pon'),
        source=src_glob('drivers/char/hw_random/*.c', 'drivers/rtc/*.c', 'drivers/thermal/*.c'),
    ),
}

facts = {
    'config_source': str(BASE / 'kernel.config'),
    'kallsyms_source': str(ROOT / 'work/current-kallsyms.txt'),
    'source_tree': str(SRC),
    'kallsyms_symbols': len(SYMS),
    'subsystems': SUBSYS,
    'device_evidence': {
        'kernel.txt': text('kernel.txt'),
        'graphics.txt': text('graphics.txt'),
        'hardware.txt': text('hardware.txt'),
        'fstab.txt': text('fstab.txt'),
    },
}
(OUT / 'dby-kernel-facts.json').write_text(json.dumps(facts, indent=1, sort_keys=True) + '\n')

lines = [f"kallsyms symbols: {len(SYMS)}", '']
for name, s in SUBSYS.items():
    cls = 'PRESENT' if any(v == 'y' for v in s['config'].values()) or any(
        s['symbols'][k] for k in s['symbols'] if not k.endswith('#count')) else 'UNKNOWN'
    lines.append(f"== {name} [{cls}]")
    lines.append('  config: ' + ', '.join(f'{k}={v}' for k, v in s['config'].items()))
    symline = []
    for k, v in s['symbols'].items():
        if k.endswith('#count') or not v:
            continue
        symline.append(f"{k}->{v[:3]}{'...' if len(v) > 3 else ''}")
    lines.append('  syms: ' + ('; '.join(symline) if symline else 'none'))
    srcs = [f for v in s['source'].values() for f in v]
    lines.append(f"  source hits: {len(srcs)} e.g. {srcs[:4]}")
    lines.append('')
(OUT / 'dby-kernel-facts.txt').write_text('\n'.join(lines))
print('\n'.join(lines[:120]))
