# task-10 离线验证：最小桌面内核候选（构建证据）

日期：2026-11-08。**未刷机、未启动设备。** 仅离线构建验证。

| 项 | 值 |
|---|---|
| 脚本 | `scripts/16_build_candidate_kernel.sh` |
| 日志 | `data/candidate-kernel-build.log`（`CANDIDATE_BUILD_EXIT_CODE=0`，exit=0） |
| 源码 | `/var/tmp/matepad11-kernel4-h7src`（DBY 4.0 4.19.157 + 补丁 0001–0006） |
| O= | `/var/tmp/matepad11-kernel4-kgapbuild`（从 `/var/tmp/matepad11-kernel4-h7build` 增量复制） |
| 工具链 | Ubuntu clang 21.1.8 + GNU aarch64 ld 2.46，-j10 |
| UTS | `4.19.157-perf+` |
| Image.gz | 22,239,120 B，sha256 `dd90233dda66c87d3d8f3cc6f886d912ed706139571652cd56a979b1a291a00f` |
| System.map | 7,414,315 B，sha256 `f247755cb1f1ad3cce1ebc565c510b8c7842c538db581c443b8d9b3b782b7ae8` |

## 生效的关键配置（从构建 .config 提取）

```
CONFIG_ANDROID_BINDERFS=y          # 保持：当前 recovery preinit 依赖 binderfs
CONFIG_BINDER_SENDER_INFO=y        # K1（BINDER_GET_SENDER_INFO b/32 + feature bit2）
CONFIG_CGROUP_PIDS=y               # K4
CONFIG_CGROUP_DEVICE=y             # K5
CONFIG_HW_F2FS_FS=y                # 既有（Huawei 改名符号）
CONFIG_PSI=y                       # 既有（DBY 已回移）
CONFIG_DRM=y / CONFIG_QCOM_KGSL=y / CONFIG_ION=y / CONFIG_DMA_SHARED_BUFFER=y
CONFIG_FS_VERITY=y / CONFIG_EROFS_FS=y
CONFIG_MODULE_SIG_FORCE=n          # 实验镜像策略（非生产）
CONFIG_LOCALVERSION="-perf+"
```

## System.map 抽查（全部命中）

- `drm_setmaster_ioctl`（K2 补丁所在函数）；`msm_gem_flush_new_pages`（K3）；
- `pids_css_alloc`、`devcgroup_css_alloc/devcgroup_online/__devcgroup_check_permission`（K4/K5 生效）；
- `binder_devices_param`（binder legacy 设备参数；BINDERFS=y 下 binderfs 也注册）；
- `proc_dsmm_init`、`fsverity_ioctl_enable_code_sign`、`fsverity_enable_with_descriptor`
  （补丁 0004/0005 carry-over，低风险）。

> 备注：`BINDER_GET_SENDER_INFO` 的 ioctl 常量在 vmlinux 中不是连续 4 字节字面量（case 编译为比较/跳转），
> 静态二进制 grep 不具判定性；以 `CONFIG_BINDER_SENDER_INFO=y` + binder.o 重编 + 源码 patch 为证据，
> 运行期验证需在 QEMU/实机上调用 ioctl。
