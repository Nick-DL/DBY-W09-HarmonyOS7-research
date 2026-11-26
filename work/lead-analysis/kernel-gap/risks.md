# task-10 风险清单与决策点

| # | 风险 | 触发条件 | 影响 | 级别 | 证据/背景 | 缓解/决策 |
|---|---|---|---|---|---|---|
| R1 | 自定义内核与当前 recovery preinit 的 binder 建立方式冲突 | 直接把旧 `outputs/kernel-h7-port/Image.gz`（`BINDERFS=n`）装进 recovery.img | binderfs 挂载失败 → preinit 用 484:major 的 mknod 失效 → H7 IPC 全断 | **高** | preinit v63：`mount("binder",...,"binder")` + symlink；旧镜像配置 `BINDERFS=n` | 下一版内核保持 `CONFIG_ANDROID_BINDERFS=y`（minimal-set K 清单）；或同步改 preinit 用 legacy binder 节点。二者必须成对变更 |
| R2 | 内核补丁 K1/K2/K3 在 recovery 通道的收益不确定 | 装了补丁但 H7 服务仍失败 | 浪费测试轮次 | 中 | K1 只影响 libipc sender-info 语义；K2 只在 H7 图形栈自己拿 DRM master 时生效（当前显示是 preinit root 直连 DRM）；K3 只影响 H7 渲染帧显示正确性 | 单变量验证：先只加 K1+K4 看 IPC/服务；再单独看显示；每次保留原 recovery.img 回退 |
| R3 | DRM master 放宽的安全面 | 任何 uid=3036/3041/1003 进程可 SET/DROP_MASTER | 仅限 recovery 测试环境；不进入日常系统 | 中 | H7 passwd 三个 uid 均为系统图形服务；补丁只放宽这三个 uid 且仍需 single-master | 仅用于实验 recovery 内核；不应用到日常 boot；文档记录 |
| R4 | SELinux stub 掩盖权限问题 | 长期 stub `libload_policy` | 服务可能以错误 context 运行；后续难收紧 | 中 | H7 policy.31 与 4.19 内核策略语义不兼容（Unknown class parameter_service） | 桌面跑通后逐服务恢复 avc 观察，再评估策略适配（内核侧不需要动） |
| R5 | 伪造 watchdog/hguard 设备 | 给 H7 提供假 `/dev/watchdog`、`/proc/sys/hguard/user_list` | H7 watchdog_service 可能误 arm PMIC 看门狗 → bark 复位 | **高** | H7-ROUND20-22：真实发生 ds45–49 约 17.8 s PMIC bark；neutralise watchdog.cfg 后 280 s 稳定 | 保持 neutralise + preinit disarm `shutdown_watchdog`；**不**在内核伪造节点（minimal-set §4.2） |
| R6 | HMFS 缺失影响 H7 storage/data 服务 | H7 storage_daemon、hmfs_sys_info 读 `/sys/fs/hmfs/userdata/*`、fstab /data=hmfs | 可能仅是日志/统计错误；也可能影响 fscrypt/压缩/配额等 H7 数据特性 | 中 | task-7：HMFS 源码未接线、MAS 链编译失败；当前 f2fs 镜像可用 | 保持 f2fs workaround；采集 storage_daemon/hmfs 相关 errno；P2 再评估（长期做 MAS 链修复+HMFS） |
| R7 | dma_heap 缺失在桌面后期爆雷 | 若最终采用 WKI 原生 media/camera/allocator 组件 | 分配失败 → 黑屏/服务崩 | 低（当前桌面链）/中（后续） | H7 核心桌面库未直接用 dma_heap；Kirin gralloc 用 `/dev/system_heap2`；libdmabufheap 仅 12 KB C ABI | U1 适配层直接用 ION/PRIME；必要时写 libdmabufheap→ION shim；最后才考虑内核回移 5.6 dma-heap |
| R8 | Kirin GPU/显示 HAL 不可用是最大工作量 | 无法替换/适配 render_service/composer | 桌面无法出帧（内核再好也无用） | **高** | gap-table D 类；H7 供体全部为 Kirin T93B 专用；DBY 为 Adreno650/KGSL | 把内核最小集与 U1/U2 用户态适配并行推进；先用本项目已验证的 DRM 上屏 + KGSL 离屏渲染铺垫 |
| R9 | 运行 config 快照与源码存在少量差异 | 以 `/proc/config.gz` 为构建基准 | 重编内核行为可能与运行内核有细微差异（私有 Kconfig 符号丢失等） | 低 | 任务-4 已记录 14–16 项配置差异（编译器派生/私有符号） | 构建后做 config diff + System.map diff；recovery 实测前备份原 recovery.img |
| R10 | 测试通道仅允许写 recovery 分区 | 内核补丁必须走 recovery.img | 若 recovery.img 装配/回退出错，可能影响恢复通道 | 中 | 用户授权：只可写 recovery/recovery_ramdisk，且每轮后恢复原厂并核对基线 | 严格按既有流程：构建→校验 header/尺寸→备份→写入→测试→恢复→SHA 核对；不在本任务执行 |
| R11 | H7 侧静态证据的时效性 | H7 用户空间后续替换/打补丁 | 需求结论可能变化 | 低 | 本审计基于当前 WKI-W10 供体 | 若换供体/改适配层，重跑 `scripts/05…13` 更新对照表 |
| R12 | binder 协议/feature 语义差异 | H7 libipc 期待 5.10 binder 行为 | 个别 ioctl/feature 语义不同（如 BINDER_FREEZE 等） | 中 | DBY 4.19 UAPI 有 b/30、b/31，无 b/32；protocol version 8 | 现有测试已用 binderfs 挂载+fd 正常；K1 补齐 b/32；若仍失败，再对照 H7 libipc 的 ioctl 全清单（脚本方法已具备） |

## 决策点（给 Lead）

1. **是否采用内核补丁路线**：采用则下一版 recovery.img 内核 = DBY 4.0 源码 + K1–K3 补丁 + K4–K5 配置
   （离线构建已给出候选与哈希）。收益：b/32、DRM master、gem flush、pids/devices cgroup 一次性补齐；
   风险集中在 R1/R2/R3。
2. **是否保持 `BINDERFS=y`**：建议保持（R1）。若坚持用旧 `BINDERFS=n` 镜像，需同步改 preinit 的 binder 建立。
3. **是否在 P0 就做 dma_heap**：建议不做（R7），先做 U1 显示 buffer 适配；dma_heap 留 P2。
4. **SELinux/watchdog 保持用户态方案**（R4/R5），不进内核补丁集。
5. **验证顺序建议**：K4/K5（配置）→ K1（b/32）→ K2（DRM master）→ K3（gem flush），每步用现有 recovery 通道
   单变量测试并保留回退；同时推进 U1/U2 用户态显示/GPU 适配（最大风险项）。
