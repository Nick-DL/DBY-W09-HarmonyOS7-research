# H7(5.10) × DBY-W09(4.19.157) 内核接口差距对照表

分类：A=已有；B=缺·可用户态 stub；C=缺·需内核补丁/配置；D=缺·需用户态适配（非内核）。
优先级：P0=进桌面必须；P1=桌面链/稳定性强相关；P2=后续功能；P3=非必需/诊断。

| # | 子系统 | 接口/节点 | H7 证据 | DBY 4.19 证据 | 分类 | 优先级 | 建议/验证 |
|---|---|---|---|---|---|---|---|
| ipc-1 | binder | /dev/binder + binderfs(fstype="binder") | H7 init/ueventd 只认 /dev/binder；libipc_single NEEDED 正常 | CONFIG_ANDROID_BINDERFS=y；kallsyms binder_init/binderfs_binder_device_create；preinit mount("binder") 成功且 open fd=484:0/1（H7-ROUND16/18） | A | P0 | 保持；下个内核镜像不要改成 BINDERFS=n（当前 preinit 路径依赖 binderfs） |
| ipc-2 | binder | BINDER_GET_ACCESS_TOKEN (b/31) | libipc_single BinderInvoker 事务路径使用 b/31；/dev/access_token_id | CONFIG_ACCESS_TOKENID=y；binder.c BINDER_GET_ACCESS_TOKEN 已有；preinit mknod access_token_id 10,46 | A | P0 | 保持 |
| ipc-3 | binder | BINDER_GET_SENDER_INFO (b/32) + feature bit2 | libipc_single 反汇编确认 b/32 0xc0286220 调用（GetSenderInfo/Transaction）；见 data/h7-binder-ioctl-evidence.md | DBY UAPI 无 b/32；feature mask 仅 bit0（ACCESS_TOKENID）；libipc 调用会返回 -EINVAL | C | P0 | 内核补丁 0001（outputs/kernel-h7-port/patches/0001-binder-sender-info-4.19.157.patch）；下个 recovery kernel 镜像带上 |
| ipc-4 | selinux | selinuxfs + policy.31 | H7 init 加载 policy.31；/sys/fs/selinux/policy；服务 secon 转换 | CONFIG_SECURITY_SELINUX=y，POLICYDB_VERSION_MAX=31（=H7 版本，可加载）；崩溃原因是策略内容不兼容（Unknown class parameter_service 等） | B | P1 | 不改内核；继续 stub libload_policy / permissive 方案；长期再议策略兼容 |
| ipc-5 | cgroup | pids 控制器 (/dev/pids) | H7 init/appspawn_common/libcgroup_sched/libxpowerservice 引用 /dev/pids/... | CONFIG_CGROUP_PIDS=n（配置缺） | C | P1 | 内核配置 +CONFIG_CGROUP_PIDS=y（改动小，下次内核镜像带上） |
| ipc-6 | cgroup | devices 控制器 | appspawn sandbox / 设备隔离路径可能使用（H7 cfg 引用 cgroup device 相关） | CONFIG_CGROUP_DEVICE=n（配置缺） | C | P2 | 内核配置 +CONFIG_CGROUP_DEVICE=y（低风险，可与 P1 一起） |
| ipc-7 | cgroup | memcg/cpu/cpuset/freezer/blkio/cpuacct (/dev/memcg 等) | H7 init 内部创建 cgroup v1 层次；init.cfg 写 /dev/memcg/perf_sensitive/... | CONFIG_MEMCG/CPUSETS/CGROUP_SCHED/CGROUP_FREEZER/BLK_CGROUP/CGROUP_CPUACCT=y；PSI=y | A | P1 | 保持；Huawei 私有 memcg 统计文件缺失只影响统计 |
| ipc-8 | cgroup | PSI /proc/pressure/memory | libmemmgrservice/libapp_manager/libeventlogger 读 /proc/pressure/memory；init.cfg chown | CONFIG_PSI=y，kallsyms psi_* 74 个（DBY 已回移） | A | P1 | 保持 |
| ipc-9 | ns | PID/USER/NET/UTS/IPC namespaces | H7 init/服务依赖 namespace | 四个 namespace 配置均为 y | A | P1 | 保持 |
| ipc-10 | hungtask | /sys/kernel/hungtask/{userlist,enable,monitorlist} | H7 appspawn 写 /sys/kernel/hungtask/userlist；init 读 hungtask enable | DBY hungtask 驱动（hungtask_insmod/htuser_post_process_userlist）；preinit 实测读写成功（v63） | A | P0 | 保持；preinit 已使用 |
| ipc-11 | hguard | /proc/sys/hguard/user_list | H7 appspawn/watchdog 路径引用（DBY 无 hguard 驱动） | kallsyms 无 hguard；DBY 未实现 | B | P2 | 勿伪造内核节点（会让 H7 误判可喂狗）；用 LD_PRELOAD/overlay 或沿用 neutralise watchdog.cfg |
| ipc-12 | watchdog | 标准 /dev/watchdog (H7 watchdog_service) | watchdog_service 字符串 "/dev/watchdog"、"Can't open /dev/watchdog" | CONFIG_WATCHDOG=n；DBY 另有 /dev/power_watchdog(10,14)、/dev/hw_shutdown_watchdog(10,45) 与 PMIC charger shutdown_watchdog sysfs（preinit 已 mknod/解除） | B | P1 | 不补内核；继续 neutralise watchdog.cfg + PMIC 看门狗 disarm（H7-ROUND20-22 已稳定 280s） |
| ipc-13 | misc | /dev/dsm /dev/dubai /dev/bbox | H7 性能/黑匣子服务使用 | DBY kallsyms 有 dsm/dubai/bbox 驱动；preinit 已 mknod dsm(10,254)/dubai(10,11) | A | P2 | 保持 |
| ipc-14 | misc | /dev/oeminfo /dev/security_info /dev/boot_partition /dev/efuse /dev/xpm | H7 专用服务使用（oeminfo_nvme_server/libactivation_lock_service/claw_sandbox 等） | DBY 无同名节点（分区数据可用 /dev/block/by-name 读） | B | P2 | 用户态 stub/重定向到分区或文件；非桌面核心 |
| ipc-15 | misc | /dev/access_token_id 权限 | H7 init.cfg chown/chmod /dev/access_token_id（access_token uid） | CONFIG_ACCESS_TOKENID=y；preinit mknod 10,46 0666 | A | P0 | 保持 |
| ipc-16 | misc | /dev/fuse | H7 init post-fs-data chmod /dev/fuse；部分服务挂载 fuse | CONFIG_FUSE_FS=y，fuse_dev_* 符号存在；节点由 ueventd/preinit 创建（misc 10,229） | A | P2 | 保持；必要时 preinit mknod |
| ipc-17 | misc | /dev/uhid + /dev/uinput | H7 ueventd 配置 /dev/uhid、/dev/uinput（蓝牙 HID 输入） | CONFIG_UHID=y，CONFIG_INPUT_UINPUT=y | A | P3 | 保持（桌面非必需） |
| ipc-18 | misc | functionfs / USB DDK | H7 USB 服务使用 configfs+ffs | CONFIG_USB_CONFIGFS=y、CONFIG_USB_CONFIGFS_F_FS=y；/dev/functionfs 非必需 | A | P3 | 保持 |
| ipc-19 | misc | memfd_create / seccomp / bpf | H7 init.cfg setparam sys.use_memfd；sandbox/seccomp | CONFIG_MEMFD_CREATE=y、SECCOMP_FILTER=y、BPF_SYSCALL=y | A | P1 | 保持 |
| ipc-20 | keyring | keyctl + fscrypt (init_global_key) | H7 init 命令 init_global_key /data；fscrypt 策略 | CONFIG_KEYS=y、FS_ENCRYPTION=y；Huawei fscrypt 扩展（HW wrapped key）可能缺 | B | P2 | 先用 f2fs/ext4 测试 /data 并观察 init_global_key 错误；必要时 stub |
| disp-1 | display | /dev/dri/card0 + renderD128 (DRM/KMS) | H7 render_service RSDrmUtil::drmNodes_、libdrm_service；display HDI | techpack msm_drm 内建（konadispconf 强制 DRM_MSM=1）；CONFIG_DRM=y；Lead 实测 legacy SETCRTC + atomic 双 plane 成功 | A | P0 | 保持；这是 DBY 显示主通道 |
| disp-2 | display | DRM SET/DROP_MASTER 权限（无 CAP_SYS_ADMIN 的 3036/3041/1003） | H7 passwd: composer_host=3036、allocator_host=3041、render_service=graphics=1003；H6 参考项目需要放宽 | DBY stock drm_ioctl 对 SET/DROP_MASTER 要求 CAP_SYS_ADMIN | C | P0 | 内核补丁 0002（outputs/kernel-h7-port/patches/0002-drm-master-native-uids-4.19.157.patch） |
| disp-3 | display | msm_gem 新页缓存 flush（PRIME/KGSL 渲染） | H7 渲染经 dma-buf/DRM 输出；Samsung A29 同类问题（64B 黑段） | DBY techpack/display/msm/msm_gem.c 对 aspace_dev=NULL 时 dma_sync 为 dummy | C | P0 | 内核补丁 0003（outputs/kernel-h7-port/patches/0003-msm-gem-flush-new-pages.patch） |
| disp-4 | display | H7 Kirin 显示节点（/dev/dpu_cmdlist、/dev/gfx_dp、/dev/graphics/fb0、/dev/mipi 等） | H7 vendor 显示 HAL/gralloc（libdisplay_buffer_vdi_impl、composer VDI）使用 | DBY 无这些 Kirin 节点；DBY 显示由 DRM 提供 | D | P0 | 不改内核；写 DBY 版 display buffer/composer 适配层（参考 Samsung y2q 路线，用 DRM+ION/PRIME） |
| disp-5 | gpu | KGSL (/dev/kgsl-3d0) | H7 图形栈原为 Maleoon/Mali；项目已验证 DBY KGSL+Adreno650 离屏渲染 | CONFIG_QCOM_KGSL=y，kallsyms kgsl_* 存在；/dev/kgsl-3d0（hardware/graphics 快照） | A | P0 | 保持；H7 render/composer 用 Mesa+KGSL 适配（用户态） |
| buf-1 | buffer | dma-buf PRIME 基础 API | H7 各 HAL 传递 dma_buf fd | CONFIG_DMA_SHARED_BUFFER=y；dma_buf_* 符号 | A | P0 | 保持 |
| buf-2 | buffer | /dev/ion（ION system heap） | H7 ueventd /dev/ion；部分旧 HAL 走 ION | CONFIG_ION=y + msm_ion system heap 内建（kallsyms ion_system_heap_*）；preinit mknod 10,62 | A | P1 | 保持；可做 DBY 分配器后端 |
| buf-3 | buffer | /dev/dma_heap/*（system/system_heap 等） | H7 ueventd 列出大量 /dev/dma_heap/*；使用方：libdisplay_buffer_vdi_impl（Kirin gralloc，/dev/system_heap2）、perf/camera/部分 chipset 库；桌面核心 render_service/samgr/appspawn 未直接引用 | CONFIG_DMABUF_HEAPS 不存在；kallsyms dma_heap 0；无 /sys/class/dma_heap | B | P2 | 优先用户态方案：替换/写 libdmabufheap.z.so→ION shim（导出 ABI 小、12KB）或 display buffer 适配层直接用 ION/DRM PRIME；若后续 media/camera 需要再回移 5.6 dma-heap+system_heap（任务-7 已给方案） |
| buf-4 | buffer | /dev/system_heap2（Kirin gralloc） | libdisplay_buffer_vdi_impl 直接打开 | DBY 无 | D | P2 | 随 Kirin gralloc 替换一起消失（用户态适配） |
| inp-1 | input | /dev/input/event*（evdev） | H7 通用 HDF input 驱动 libhdi_input_udriver 用 /dev/input；触摸/笔 | CONFIG_INPUT_EVDEV=y；hardware.txt：input_mt_wrapper、huawei,ts_pen 输入设备存在 | A | P0 | 保持；桌面触摸走通用 HDF input（用户态启用） |
| inp-2 | input | /dev/input_mt_wrapper、/dev/ts_aft_get_info（Kirin 触摸） | libhw_touchscreen.default.so / libthp_v3 使用 | DBY 无同名 char 节点（仅有同名 input 设备） | B | P1 | 改用 H7 自带通用 HDF input udriver（libhdi_input_udriver）+ evdev；或 stub 库 |
| inp-3 | input | /dev/hdf_input_event* | HDF input host 用户态驱动节点 | HDF 用户态驱动自建，不需要内核 | A | P1 | 保持 |
| snd-1 | audio | /dev/snd/*（ALSA） | H7 audio HAL 走 ALSA 通用路径（部分 Kirin DSP 节点） | CONFIG_SND=y，snd card0（hardware.txt） | A | P2 | 桌面非必需；Kirin audio HAL 需用户态适配 |
| fs-1 | filesystem | EROFS / overlay / tmpfs / ext4 | H7 /usr /vendor /chip_prod /sys_prod /cust 均为 EROFS；overlay 用于可写层 | CONFIG_EROFS_FS=y（HUAWEI_EXTENSION=y）、OVERLAY_FS=y、TMPFS=y；preinit 实测挂载成功 | A | P0 | 保持 |
| fs-2 | filesystem | f2fs（/data 替身） | H7 fstab 要 hmfs；Lead 已用 f2fs 镜像挂 /usr/data 作为 workaround | CONFIG_HW_F2FS_FS=y（Huawei 改名符号），/proc/filesystems 有 f2fs | A | P0 | 保持 f2fs workaround；hmfs 缺失见 fs-3 |
| fs-3 | filesystem | HMFS（/data 原生 fstab 类型） | H7 fstab /data=hmfs；hmfs_sys_info 读 /sys/fs/hmfs/userdata/*；storage_daemon | CONFIG_HMFS_FS 不可用：源码未接线，MAS 链编译失败（task-7 结论）；/proc/filesystems 无 hmfs | D | P2 | 继续 f2fs 替代；若 storage_daemon 强依赖 hmfs ioctl 再评估（内核回移工作量大） |
| fs-4 | filesystem | dm-verity / hvb | H7 fstab hvb 标志；init_early hvb 校验 | CONFIG_DM_VERITY=y；无 hvb 驱动，但 Lead 流程已用 loop 挂载绕过 | B | P2 | 保持绕过（fstab 改写/loop 挂载），不需要内核 hvb |
| fs-5 | filesystem | /dev/__parameters__（param 工作区） | H7 init 自建目录 + open/ftruncate/mmap 共享文件 | TMPFS/SHMEM=y；任务-7 已证明无需内核 param 驱动 | A | P0 | 保持用户态目录方案 |
| fs-6 | filesystem | /dev/block/by-name/* + PARTNAME uevent | H7 ueventd/init 用 by-name 访问 misc/bootctrl 等 | qcom ufs 提供 PARTNAME uevent（baseline 分区操作可用）；preinit 直接 mknod sdaX | A | P1 | 保持 |
| dbg-1 | debug | /dev/pmsg0 + pstore mount | H7 init.cfg mount pstore + chmod /dev/pmsg0 | CONFIG_PSTORE=n（pstore_* 0 符号） | B | P3 | 可忽略（preinit 已容忍 mount 失败）；需要崩溃日志时再评估开启 PSTORE/PMSG |
| dbg-2 | debug | /proc/gpu_memory /proc/gpumem_process_info /proc/ashmem_process_info | H7 render_service/图形服务读（统计用途） | DBY 无对应 proc 节点（KGSL/ashmem HuaWei 版无这些统计） | B | P3 | open 失败一般只影响统计；必要时 LD_PRELOAD 返回空文件 |
| dbg-3 | debug | /proc/transaction_proc | H7 samgr 读 /proc/transaction_proc | DBY binder 有 binder_transaction_proc 扩展（kallsyms） | A | P1 | 保持 |

图例说明：
- A: 已有（内核已提供）
- B: 缺·可 stub（用户态可绕过）
- C: 缺·需内核补丁/配置
- D: 缺·需用户态适配（非内核）

数据来源：`data/h7-path-requirements.tsv`（32,255 个 H7 二进制/758 个配置文件的路径抽取）、
`data/h7-targeted-hits-clean.txt`、`data/h7-desktop-chain-hits-clean.txt`、
`data/dby-kernel-facts.txt`、`data/dby-config-crosscheck-clean.txt`、
`data/final-crosscheck-clean.txt`、`outputs/baseline-20261107/*`（设备 /proc 快照）、
`work/current-kallsyms.txt`（设备 /proc/kallsyms）、`work/dby4-kernel-reference`（DBY 源码）。
