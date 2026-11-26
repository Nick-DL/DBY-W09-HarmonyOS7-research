# 进桌面"必须补/可 stub/已有"最小集合（task-10）

依据：`gap-table.md`（42 项分类）。**结论先行**：DBY 4.19 内核已覆盖进桌面的绝大部分硬需求；
真正需要内核侧变更的最小集合是 **3 个源码补丁 + 2 个内核配置**（全部可离线构建验证，不必先刷机）；
其余缺口通过用户态适配/stub 解决，或属于 P2+ 功能。

## 1. 必须的内核补丁/配置（P0 内核侧，共 5 项）

| # | 项 | 现状（DBY stock） | 变更 | 依据 | 离线验证 |
|---|---|---|---|---|---|
| K1 | `BINDER_GET_SENDER_INFO`(b/32)+feature bit2 | 无 b/32；feature mask 仅 bit0 | 补丁 `outputs/kernel-h7-port/patches/0001-binder-sender-info-4.19.157.patch` | H7 `libipc_single`：`BinderInvoker::GetSenderInfo`/`Transaction` 直接发 `0xc0286220`；证据 `data/h7-binder-ioctl-evidence.md` | 构建后 config `CONFIG_BINDER_SENDER_INFO=y`；`System.map`/反汇编确认 ioctl case 存在；QEMU/实机后续用 H7 libipc 验证返回 0 |
| K2 | DRM SET/DROP_MASTER 放开 UID 3036/3041/1003 | 仅 CAP_SYS_ADMIN | 补丁 `0002-drm-master-native-uids-4.19.157.patch` | H7 `/system/etc/passwd`：composer_host=3036、allocator_host=3041、render_service=graphics=1003；Samsung H6 参考项目同款补丁 | `System.map`/源码 diff 复核；后续用 uid 1003 测试进程调 SET_MASTER 返回 0 |
| K3 | `msm_gem` 新页缓存 flush | aspace 为空时 dma_sync 走 dummy | 补丁 `0003-msm-gem-flush-new-pages.patch` | H7 渲染经 dma-buf/PRIME+KGSL；Samsung A29 实测同类 64B 黑段 | 代码审查 + `System.map`（msm_gem_flush_new_pages）；后续 H7 上屏对比 |
| K4 | `CONFIG_CGROUP_PIDS=y` | **未开启** | 仅配置 | H7 init/appspawn/libcgroup_sched 使用 `/dev/pids/...`；证据 `data/final-crosscheck-clean.txt` | 构建后 `/proc/cgroups` 含 pids；QEMU 可验证 |
| K5 | `CONFIG_CGROUP_DEVICE=y` | **未开启** | 仅配置 | H7 sandbox/appspawn 设备隔离路径 | 构建后 `/proc/cgroups` 含 devices |

**保持不变（关键）**：
- `CONFIG_ANDROID_BINDERFS=y` —— 当前 recovery preinit 依赖 binderfs 挂载（fstype=`binder`）+ symlink `/dev/binder`；
  **不要**切到 `BINDERFS=n`（此前 `outputs/kernel-h7-port/Image.gz` 是 `BINDERFS=n` 配置，直接用于当前 preinit 会破坏 binder 建立）。
- `CONFIG_MODULE_SIG_FORCE`：沿用实验镜像策略（=n）或按用户安全要求恢复；recovery 测试不需要 OEM 模块。
- `CONFIG_LOCALVERSION="-perf+"`：与设备 vermagic 对齐。
- `CONFIG_PSI / CONFIG_ION / CONFIG_ASHMEM / CONFIG_UHID / CONFIG_HW_F2FS_FS / CONFIG_HMDFS_FS / CONFIG_DRM` 等已有项不要动。

## 2. 离线构建与验证（不刷机）

**本任务已完成一次离线构建验证（2026-11-08，exit=0）**：

| 项 | 结果 |
|---|---|
| 脚本 | `scripts/16_build_candidate_kernel.sh` |
| 日志 | `data/candidate-kernel-build.log`（`CANDIDATE_BUILD_EXIT_CODE=0`） |
| 源码 | `/var/tmp/matepad11-kernel4-h7src`（DBY 4.0 源码 + 补丁 0001–0006，含 0004/0005 carry-over） |
| O= | `/var/tmp/matepad11-kernel4-kgapbuild`（从既有 h7build 增量复制；未触碰 compilecheck 归档） |
| Image.gz | 22,239,120 B，sha256 `dd90233dda66c87d3d8f3cc6f886d912ed706139571652cd56a979b1a291a00f` |
| System.map | 7,414,315 B，sha256 `f247755cb1f1ad3cce1ebc565c510b8c7842c538db581c443b8d9b3b782b7ae8` |
| UTS | `4.19.157-perf+`（与设备 vermagic 对齐） |
| 生效配置 | `ANDROID_BINDERFS=y`、`BINDER_SENDER_INFO=y`、`CGROUP_PIDS=y`、`CGROUP_DEVICE=y`、`HW_F2FS_FS=y`、`PSI=y`、`DRM=y`、`QCOM_KGSL=y`、`ION=y`、`DMA_SHARED_BUFFER=y`、`MODULE_SIG_FORCE=n`、`LOCALVERSION="-perf+"` |
| 符号抽查 | `System.map` 含 `pids_css_alloc`、`devcgroup_css_alloc`、`drm_setmaster_ioctl`、`msm_gem_flush_new_pages`、`proc_dsmm_init`、`fsverity_ioctl_enable_code_sign`、`binder_devices_param` 等 |
| 状态 | **仅离线构建验证，未在设备上启动**；是否装入 recovery.img 由 Lead 决定 |

说明：候选构建包含树中已有的补丁 0004（proc/dsmm）与 0005（code-sign），二者为上一个任务的 carry-over
（低风险）；若 Lead 要求"严格最小"，可只保留 0001–0003 后重编，脚本一行开关即可。

复跑：
```bash
# WSL，root
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-gap/scripts
bash 16_build_candidate_kernel.sh
```
离线验证清单（按序）：
1. `CANDIDATE_BUILD_EXIT_CODE=0`（以实际 exit code 判定，不用 tee/Get-Content 退出码）；
2. `include/generated/utsrelease.h` == `4.19.157-perf+`；
3. `.config` 中 K1/K4/K5 与 `ANDROID_BINDERFS=y`/`PSI=y`/`HW_F2FS_FS=y` 等生效（本次已核对）；
4. `System.map` 存在 `drm_setmaster_ioctl`、`msm_gem_flush_new_pages`、`proc_dsmm_init`、
   `pids_css_alloc`、`devcgroup_css_alloc`、`binder_devices_param`（本次已核对）；
5. 与设备 `/proc/kallsyms` 快照做符号 diff，确认没有意外删除关键子系统符号；
6. **QEMU（可选，推荐）**：`qemu-system-aarch64` 尚未安装；可装 `qemu-system-arm` 后
   `-M virt -kernel Image -initrd 小 initramfs -append "console=ttyAMA0"` 启动，验证
   `/proc/cgroups` 含 pids/devices、`/dev/dri`、binder ioctl（b/32）等纯内核路径（DBY 专有驱动不会在 virt 上出现，
   但本最小集全部与板级无关）。
7. 最后才由 Lead 决定是否把该 `Image.gz` 装入 **recovery.img**（写 recovery 分区，用户已授权）实测；
   本审计不执行任何设备操作。

> 注意：候选 Image.gz 是"最小桌面内核"验证件，**尚未与 preinit/H7 用户空间实机联调**；
> 且其 config 与 `outputs/kernel-h7-port/` 旧镜像不同（本候选 **BINDERFS=y**、额外 K4/K5），不要混用。

## 3. 用户态（非内核）前置条件——进桌面真正的工作量

| # | 项 | 说明 | 建议 |
|---|---|---|---|
| U1 | H7 显示 composer/gralloc 适配 | H7 原为 Kirin DPU/gralloc（`/dev/dpu_cmdlist`、`/dev/gfx_*`、`/dev/graphics/fb0`、`/dev/system_heap2`）；DBY 只有 DRM+KGSL | 参考 Samsung H6 的 y2q 路线：实现 DBY 版 display buffer/composer HDI（DRM+ION/PRIME），先保证 render_service 能出帧 |
| U2 | H7 render/GPU 适配 | H7 图形栈原为 Maleoon/Mali；DBY 为 Adreno 650/KGSL | 用 DBY vendor 的 Adreno EGL/GLES 库 + KGSL（项目已验证离屏渲染），必要时 Mesa；内核侧 KGSL 已具备 |
| U3 | 输入 | H7 Kirin 触摸库用 `/dev/input_mt_wrapper`、`/dev/ts_aft_get_info`；DBY 无这些 char 节点 | 改用 H7 自带通用 HDF input（`libhdi_input_udriver` 走 `/dev/input`，DBY evdev 已具备） |
| U4 | SELinux | policy.31 内容与 4.19 内核语义不兼容（Unknown class） | 继续现有 `libload_policy` stub/permissive 测试；**不要**为此改内核 |
| U5 | watchdog / PMIC | H7 watchdog_service 无对应喂狗路径；PMIC charger watchdog 会被武装 | 继续 neutralise `watchdog.cfg` + preinit disarm `shutdown_watchdog`；**不要**伪造 `/dev/watchdog`、`/proc/sys/hguard/user_list` |
| U6 | /data 文件系统 | H7 fstab 要 HMFS；公开源码 HMFS 不可编译（task-7） | 继续 f2fs 镜像 workaround；记录 storage_daemon/hmfs_sys_info 的 errno，评估后续 |
| U7 | dma_heap（P2） | H7 核心桌面库未直接用 `/dev/dma_heap`；Kirin gralloc 用 `/dev/system_heap2` | 优先 U1 适配层用 ION/PRIME；如需，写 `libdmabufheap.z.so`→ION shim（该库仅 12 KB、C ABI）或再回移 5.6 dma-heap |
| U8 | 其他 Kirin 节点 | oeminfo/security_info/boot_partition/efuse/xpm/npu/camera/audio DSP 等 | 用户态 stub/重定向；不进首帧桌面关键路径 |

## 4. 明确"不要改内核"的项（避免负收益）

1. **param 驱动**：`/dev/__parameters__` 是 H7 init 自建 tmpfs 目录（任务-7 已源码+反汇编证明）；
   加 misc 设备会让 H7 `open("/dev/__parameters__/<ws>")` 得到 ENOTDIR。
2. **hguard / 标准 watchdog / PMIC watchdog**：伪造节点或驱动可能让 H7 watchdog_service 认为可喂狗，
   反而在 PMIC bark 时限内不复位/或误 arm；现用户态 neutralise 已让 H7 稳定 280 s。
3. **SELinux 内核支持**：DBY 4.19 已支持 policy v31（`POLICYDB_VERSION_MAX=POLICYDB_VERSION_INFINIBAND=31`），
   崩溃根因是策略内容，不是内核版本。
4. **HMFS**：源码未接线且 MAS 链编译失败（6 errors），本阶段不做；f2fs 替代已工作。
5. **Kirin 显示/GPU 节点**：不是"补内核"能解决的，应做 U1/U2 用户态适配，避免把两条驱动栈同时塞进内核。
6. **dma-buf heaps 回移**：当前不进 P0；留 P2，且优先用户态 shim。

## 5. 风险等级汇总

| 项 | 风险 | 级别 | 缓解 |
|---|---|---|---|
| K1–K3 内核补丁 | 与当前 recovery 测试栈的交互不确定（binder master/gem flush 只在特定路径触发） | 中 | 先在 recovery 通道单变量测试；保留原 recovery.img/ramdisk 回退 |
| K4–K5 配置 | cgroup pids/devices 代码路径与华为 cgroup 扩展交互 | 低 | 配置-only，可单独回滚 |
| U1/U2 显示/GPU 适配 | 工作量大、是进桌面主风险 | **高** | 先做最小 render_service 出帧验证，再谈 launcher |
| U4 SELinux stub | 掩盖真实权限问题 | 中 | stub 下跑通后再逐条收紧，记录 avc |
| U5 watchdog | 调试期 PMIC 复位 | 中 | 已缓解；任何新镜像都保持 neutralise 且验证 280 s |
| U6 HMFS | storage_daemon/长期数据路径异常 | 中 | f2fs + 记录 errno；P2 再评估 |
| U7 dma_heap | media/camera 后期可能缺 | 低（当前） | 用户态 shim |
