> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# DBY-W09 × HarmonyOS 7 三对话研究进度报告

生成时间：2026-11-21 23:00（北京时间）  
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`  
覆盖范围：项目内三个连续研究对话（2026-11-07 至 2026-11-21）  
当前状态：目标已被用户暂停（paused），**未达到验收**；设备仍为 HarmonyOS 4.3 正常开机，无刷写、无重启。

---

## 0. 一页结论

### 0.1 已经做到什么

1. 选定并核验了 HarmonyOS 7 供体：WKI-W10 平板包 `207.0.0.109(SP6)`，完成整包哈希、组件解包与部分签名结构审计。
2. 打通了 DBY-W09 的 recovery 实验通道：自定义 initrd 能挂载供体 5 个 EROFS 分区、`switch_root` 并执行 H7 二阶段 `init`；每轮自动回 Android，分区可回滚。
3. 完成过原厂 4.19 内核的完整 `compilecheck`，并审计了 OEM 模块 ABI；结论是当前构建**不可刷、不可加载 OEM 模块**。
4. 在 Android 侧建立私有 chroot 实验室（h7lab），实现秒级迭代；用 blackbox 证据查清了两类 `AP_S_PANIC` 的真实来源。
5. 让 H7 用户态 RenderService 稳定启动，进入 DRM 枚举、VDI 热插拔与 composer 注册；DBY 侧 composer 报告 `1600×2560@60`。
6. 在专用 binder 节点上让 H7 SAMgr 成功注册 context manager，并发布 SA 10（RenderService）。
7. 证明客户端 binder 请求**确实到达** H7 SAMgr，通过 interface token 与 handler map，request code 为 `12`（`CheckSystemAbilityImmeInner`）。
8. 恢复出 SAMgr 关键符号并定位权限门：`0x8ed2c` 调用 `CheckGetSAPermission`，`0x8ed30` 按返回值分支。

### 0.2 还没有做到什么

| 验收项 | 状态 | 说明 |
|---|---|---|
| DBY 面板显示真实 H7 组件渲染的界面 | **未完成** | 只有自绘 OOBE 截图；没有 H7 首帧上屏 |
| 至少一次实体触摸改变 H7 界面状态 | **未完成** | 触摸设备已识别、输入服务配置已提取，但 SA 3101 未成功运行到窗口 |
| 保留同轮“真机画面 + H7 渲染 + 输入”证据 | **未完成** | 现有证据链停在 SAMgr 权限/查询与 reply 处理 |
| 真实 H7 客户端取得 RenderService | **未完成** | `GetRenderService()` 返回空 `sptr`（0,0） |
| 取得 connect token | **未完成** | 因屏幕 ID 全为 `-1`，`GetConnectToRenderConnection()` 从未被调用 |
| H7 buffer 交给 DBY composer/KMS 上屏 | **未完成** | composer 能枚举面板，但没有收到 H7 客户端首帧 |

### 0.3 当前最前沿的阻塞点

当前故障已从“Binder 完全不通”收敛为：

```text
客户端 -> SAMgr: CheckSystemAbilityImmeInner (code 12)
        -> CheckGetSAPermission(saId)
        -> 0x8ed30 分支
        -> 若 w0==0：进入 0x8ee40 拒绝路径
        -> 若 w0==1：继续 SA 查找
        -> 最终客户端仍得到空 RenderService proxy / 空 connect token
```

`0x8ed30` 处 `w0` 的真实值**尚未在设备上测得**。本轮已生成三个探针并改好 runner，但目标被暂停，尚未推送、尚未运行。

### 0.4 设备与环境现状（只读核对）

- 设备：DBY-W09，序列号 `DEVICE_SERIAL_REDACTED`，骁龙 865 / Adreno 650。
- 当前系统：HarmonyOS 4.3.0.196(C00E100)，Android 12，内核 `4.19.157-perf+`。
- `sys.boot_completed=1`；设备时间 2026-11-21 22:57，uptime 5:05。
- 宿主 `samgr` PID 942、`vendor.qti.hardware.display.composer-service` PID 1194 均存活。
- 本轮零刷写、零重启；当前 `ps` 仅见宿主 samgr/composer，本轮未启动新的 H7 实验进程。

---

## 1. 项目目标、验收与硬约束

### 1.1 用户目标

在华为 MatePad 11 DBY-W09 的物理面板上，显示由**真实 HarmonyOS 7 系统组件**渲染的开机向导、桌面或其他系统界面，并用**至少一次实体手指触摸**改变该界面状态。允许显示与硬件适配暂不完整，但必须保留同一轮的真机画面、H7 渲染证据与输入证据。

### 1.2 不可越过的边界

- 禁止杀宿主 `samgr`（942）与 composer（1194）。
- 只使用现有 binderfs 节点 `/dev/binderfs/h7-lab-token-20261121-2`（设备号 `0x1e4:6`）。
- 禁止创建、卸载、销毁 binderfs。
- 禁止刷写、重启、修改分区、修改宿主 SELinux 策略。
- ADB 注入只能用于调试；最终触摸必须实体完成。
- 不能拿 HarmonyOS 4.3 画面冒充 H7。
- 当前可用 WSL ，没有可靠 Windows NDK，不能声称重新编译过 C/C++。
- 私有 chroot 内的实验补丁可以接受，但不能声称宿主系统已修复。

### 1.3 历史事故带来的额外约束

2026-11-07 曾在原厂内核上创建并卸载 binderfs，触发 refcount 下溢导致内核 panic。此后项目固定为“只复用已有节点，不创建/卸载 binderfs”。这条约束直接决定了当前实验只能在既有 `h7-lab-token-20261121-2` 上进行。

---

## 2. 三个对话索引

| 编号 | 对话标题 | 线程 ID | 时间 | 主要产出 |
|---|---|---|---|---|
| A | 研究 MatePad 11 移植 HarmonyOS 7 | `01a1b579-8760-7211-b828-9d1487bc5f20` | 2026-11-07 18:06 起，最后更新 11-21 18:15 | 供体、recovery、内核、GPU、h7lab、bbox、composer/VDI、SAMgr/参数/HDF、输入准备 |
| B | 验证 H7 桌面渲染与触摸 | `01a1fdb5-688e-7163-bcbe-30092a828f10` | 2026-11-21 18:44–20:54（成功回合）；21:36–21:39 三次失败/中断 | 修正断点器；ProcessScreenConnected；空 GetRenderService；vtable 目标；binder EINVAL |
| C | 继续研究 MatePad 11 移植 HarmonyOS 7 | `01a1fe54-6d59-7b13-abbe-e9c2ff440b61` | 2026-11-21 21:38–22:54 | binder fd/device 对齐；transaction 到达 SAMgr；code 12；权限门定位；三探针与 runner 补丁 |

说明：

- 对话 B 的成功回合之后有三次重试，分别因 `Model not found: deepseek-flash` 失败和两次 `interrupted`，没有可用输出；B 的有效内容来自那一次成功回合及项目内报告。
- 对话 C 即本报告所在线程；用户已将 goal 置为 paused，故本轮只做文档整理，不继续设备实验。
- 项目目录内目前有 `outputs/reports` 下 367 个文件（74 份 Markdown 报告、159 个日志、26 个 JSON 清单），另有 72 个 `candidate-h7-ds*` 与 33 个 `graphics-line-ds*` 实验目录，构成三对话的主要原始证据。

---

## 3. 对话 A：从整机移植研究到 H7 首帧链路（2026-11-07 → 11-21）

对话 A 是项目主体，时间跨度两周，完成了供体选择、启动通道、内核与用户态验证、图形栈接入和输入预研。它最初以“可刷入 ROM”为主线，后因验收标准收窄为“面板显示 + 实体触摸证据”，逐步转向 Android 侧实验室与首帧链路。

### 3.1 供体固定与证据

- 供体：WKI-W10（MatePad Air 12 / Kirin T93B 路线）HarmonyOS 7。
- 版本：Base `WKI-LGRP7-CHN 207.0.0.109(SP6)`；Cust `207.0.0.107(C00)`；Preload `207.0.0.5(C00R5)`。
- 已完成 Base 62 个、Preload 5 个组件的哈希校验；整包 Base ZIP 为 9,592,098,543 字节，SHA-256：

```text
6b9be1059bd4c1789c9699a3a91b0a971aa2c155f91bf310e28e315e2be7f278
```

- 结论：下载与解包一致；**不代表华为签名信任链已验证**，也不能把供体硬件驱动直接用于 DBY。

### 3.2 recovery 通道与 H7 init 首次跑通

建立了可重复、可回退的 recovery 实验通道：

- 通过替换 `recovery_ramdisk` 启动自定义 initrd；正常 `boot/ramdisk/dtbo/super/userdata` 未改动。
- 自写 initrd 第一件事清 BCB，并启动 150 秒 deadman，失败后自动回 Android。
- 回滚镜像与基线哈希记录在 `outputs/baseline-20261107/`。
- 进入 recovery 使用 `adb reboot recovery`，不能用长按音量上（那是 eRecovery）。

里程碑 C5（`H7-BRINGUP-MILESTONE-20261108.md`）：

- 5 个 loop 全部附加成功；
- 5 个供体 EROFS 分区全部挂载；
- `init_early` 成功 `switch_root` 到 H7 `/usr`；
- 成功 exec `/bin/init --second-stage`。

二阶段 init 随后快速复位。kmsg 与二进制字符串证明它需要：

```text
/dev/__parameters__  /dev/binder  /dev/access_token_id
/dev/bbox            /dev/dma_heap /dev/block/by-name/<part>
/vendor/etc/fstab.<hw>
```

DBY 4.0 源码核对结果：无 param 驱动、无 `dma_heap`；有 `fs/hmfs`、accesstokenid、blackbox、dsm。首轮判断“首要怀疑 param 驱动”，但没有把它当作唯一原因。

### 3.3 内核编译可行性、模块 ABI 与“不可刷”结论

- 完整内核 `compilecheck` 成功退出 0：
  - `Image.gz`：22,245,743 字节；
  - SHA-256：`3e9b48c1ae49bae8d2609e6fc1cf8ae29b2bf0a74e42e2e94938e54a4115e984`；
  - `vmlinux`：508,117,192 字节。
- 该构建使用 generated key 配置，**不是可刷内核**，也不兼容 OEM 签名模块。
- 11 个原厂 `.ko` 与重编树逐符号核对，全部存在 CRC 差异；`msm_11ad_proxy` 为 68 匹配 / 13 不同，含 `module_layout`；vermagic 也有 `perf+` 与 `perf` 差异。
- 模块构建生成 9 个 `.ko`（未加载）；修复了 `objcopy` 原地重写删除签名尾部的问题；15 个导出文件 SHA-256 复核一致；11 个模块均识别标准签名。
- 结论：改版本串或伪造 CRC 不能解决；内核编译“能过”不等于可启动、可加载 OEM 模块。

### 3.4 H7 用户态 runtime 与 GPU 离屏验证

已完成的关键验证：

- H7 `libc` 正常 PT_INTERP 执行；malloc/free、snprintf、时钟、pthread、TLS 隔离通过。
- H7 libc + 43 个库 + 固定 hmos2sweet Mesa，在原厂 4.19 内核上通过 KGSL 绘制：
  - FD650；
  - GLES 3.2；
  - 红色像素正确；
  - 进程退出 0。
- 该结果证明 H7 用户态可以调用骁龙 GPU 做**离屏**渲染；没有 DRM/屏幕控制，不能算上屏。
- 供体原生 GPU 路径是 Maleoon（`libmaleoon_v300.so`，SONAME `libhvgr.so`，需要 `/dev/hvgr0`）；DBY 无该节点，因此必须走 DBY 自己的 KGSL/Mesa 或兼容层。

### 3.5 Android 侧实验室 h7lab 与 AP_S_PANIC 真相

为摆脱“每轮刷 recovery、4–7 分钟”的循环，建立了 Android 内私有 chroot 实验室：

- 私有 mount namespace，`mount --make-rprivate /`；
- 供体 `system.img` 只读 loop + EROFS + overlay；
- 私有 binderfs（当时节点 `484:4..7`）；
- tmpfs `/dev` + mknod；
- chroot 后直接运行 H7 `/system/bin/sh`、`samgr`；
- 单次迭代从分钟级降到 10–30 秒。

实测坑：

- 用 `pkill -f /system/bin/samgr` 曾误杀 Android 自己的 samgr，导致系统重启；
- `unshare -m` 后未设私有传播会把实验挂载泄漏到 Android；
- 实验台不能改变 HDF/GPU 的硬阻塞。

通过 Huawei blackbox（`/data/log/bbox/*/last_kmsg`）查清 `AP_S_PANIC` 有两类：

1. H7 init 的 bootfail 处理器主动写 `/proc/sysrq-trigger`（内容 `c`）触发内核 crash；
2. Huawei erofs 插件在读取 symlink 目标时触发 `kernel BUG at .../erofs_4_14/inode.c:160`。

规避：

- 把 `/proc/sysrq-trigger` bind 到普通日志文件；
- 在 overlay upper 预置 46 个 symlink 对应的真实文件副本；
- ds127 实测 RenderService 稳定运行 150 秒以上不再复位。

随后仍有两个硬阻塞：

- DBY 4.19 没有 Huawei HDF `dev_mgr` 节点，`hdf_devmgr` 打开 `/dev/dev_mgr` 失败后 exit 1；
- 没有 `/dev/hvgr0`，供体原生 Maleoon GPU 路径不可用。

h7lab 后期还解决了 H7 init 的 SELinux policy 加载：二进制 patch `libselinux.z.so` 的 `security_getenforce` 与 `is_selinux_enabled` 入口为 `mov w0,#0; ret`，使 init 走到 `init finish`。这是**私有实验补丁**，不是宿主策略修复。

### 3.6 composer / VDI / 面板链路

- 建立 DBY 侧 composer wrapper，用供体 `libcomposer` 工厂加载真实 HDI 实现。
- 真机 DRM 枚举通过，DBY composer 报告：
  - 面板 `1600×2560@60`；
  - 热插拔注册成功；
  - modes 正常。
- RenderService 进入 `RSScreenManager::Init`、`HdiBackend::RegScreenHotplug`、`HdiDevice::GetInstance`、`IDisplayComposerInterface::Get`，并执行回调注册。
- 但 RenderService 多次在枚举后以信号 42 退出；尚无真实 Commit/首帧。
- 另建双 plane KMS 原型：按内部 DSI、1600×2560@60、CRTC 能力与像素格式找候选，先 TEST_ONLY，再同步提交同一 FB 的左右两半；最终 composer 构建 SHA-256 为：

```text
c96522d454de66d6c95b67c1814b9e858aa8c36aabcc18a62386a1e5f2f51f84
```

- 已确认 DBY 面板、双 plane、线性缓冲区和实体触屏是可用基础；缺的是 H7 客户端真实缓冲区与首帧交接。

### 3.7 SAMgr、参数服务与 HDF 权限

这一阶段把问题从“服务起不来”推进到“服务身份与权限”：

- 在既有 binderfs 上通过 `BINDER_CTL_ADD` 创建普通节点（484:4、484:5、484:6），未新建 binderfs 挂载。**这是历史轮次的做法；当前约束已收紧为只复用现有 `h7-lab-token-20261121-2`，不得再创建节点。**
- donor SAMgr 成功打开专用节点并完成 context manager ioctl（`0x4018620d`）。
- 旧节点上 UID 5555 注册返回 `-EPERM`；在**新建且未注册**的 484:5 上，UID 5555 首次注册成功（返回 0）。说明旧节点失败与“节点已有不同 UID 的管理器”相符，不能简单归因 SELinux。
- 参数服务线：
  - 独立 param-only init 可生成 socket 并进入 epoll；
  - SAMgr `SetParameter` 最初返回 `-14700103`（权限拒绝）；
  - 加载 donor `samgr.para.dac` 后仍拒绝；
  - 按 donor UID/GID 5555 + 补充组启动后仍为 `-14700103`；
  - 加载 `libparaperm_checker.z.so` 与 parameter_contexts 后变为 `-14700104`；
  - 补全 `InitParamService → LoadSpecialParam → StartParamService` 阶段后仍回到 `-14700103`。
  - 结论：socket ready ≠ ready 参数已发布；正常权限检查仍拒绝实验身份。
- HDF 线：
  - `hdf_devmgr` 尝试注册 SA 5100 返回 1；
  - SAMgr 同轮记录 `AddSystemAbilityInner PERMISSION DENIED`；
  - H7 原生 Surface 的缓冲申请因此卡在 HDF 管理器。

### 3.8 输入与触摸准备

- 真机只读 `getevent -lp` 确认：
  - `/dev/input/event2`（`input_mt_wrapper`）是手指触摸设备；
  - X 范围 0–12799，Y 范围 0–20479；
  - `event3` 是手写笔。
- 与 1600×2560 面板对比，原始坐标恰好是每像素 8 个单位；像素坐标可用 `floor(raw/8)`，边界 1599/2559。横屏方向仍需真实窗口点击核对。
- WKI 输入配置指定 `sa_main /system/profile/multimodalinput.json`，系统能力 3101，`run-on-create=true`；已提取 178 个 ELF 依赖清单 `H7-INPUT-ELF-MANIFEST.json`。
- 真机输入启动尝试：
  - `sa_main` 读 profile、打开专用 Binder、ioctl 成功；
  - 但 `DoStartSAProcess` 在 `0x174b0` 调用 `CheckSystemAbilityManagerReady`，`0x174c0` 读到 `w0=-1`，在 MMI 库装载前退出；
  - 后续 binder 跟踪出现 `BR_DEAD_REPLY`；
  - 换用新建 484:5 后 `BR_DEAD_REPLY` 消失，但 `sa_main` 仍以 0 退出，未打开 `libmmi-server` 或 evdev。
- 结论：输入服务尚未注册；触摸验收还不能开始。

### 3.9 对话 A 的阶段结论

- “能运行 H7 用户态、能离屏渲染、能让 composer 看到面板”已经成立。
- “H7 客户端取得 SA 10、拿到 connect token、把首帧交给 DBY composer、实体触摸改变界面”尚未成立。
- 对话 A 末尾给出的根因判断是：客户端 `GetSystemAbility(10)` 调用目标为 `handle 0/node 0`，返回 `29189/-22 (EINVAL)`，请求没有到达 `SystemAbilityManagerStub::OnRemoteRequest`。
- 这个判断在对话 C 被**部分推翻**：请求实际上到达了 SAMgr，失败发生在更后面的权限门/查询或 reply 处理。

## 4. 对话 B：首帧阻塞收敛到 Binder（2026-11-21 下午）

### 4.1 对话背景

用户更换供应商后开启新对话，要求优先验证：

1. donor RenderService 到 DBY composer 的调用；
2. 客户端合成缓冲区到面板的交接；
3. H7 触摸事件。

对话 B 读取对话 A 的交接文档与报告后，没有重复旧阶段，而是直接检查 RenderService 客户端为何拿不到屏幕。

### 4.2 修正断点器：原先的“命中”不可靠

旧追踪器把函数入口改成 `brk` 后没有恢复原指令，线程会停在入口，后续流程并未执行。B 修正为：

- `SIGTRAP` 后恢复原 4 字节 AArch64 指令；
- 使用 8 字节 `PEEKTEXT/POKETEXT` 时保留相邻 4 字节，避免下一指令被清零；
- 单步一次后清除待交付 `SIGTRAP`；
- 多线程模式支持 `TRACECLONE`，可延迟附着现有进程的全部 task。

因此，只有同时满足以下条件的轮次才可用：

```text
SA10_READY=1
RENDER_ALIVE_AFTER_CLIENT=1
追踪器无 FAULT
```

### 4.3 ProcessScreenConnected 确实执行，但服务端屏幕仍为空

有效轮次：

- `RSScreenManager::ProcessScreenConnected(0)` 在 `x1=0` 命中；
- RenderService 在客户端之后仍存活；
- DBY composer 继续报告 `1600×2560@60`、热插拔和 modes；
- 客户端仍输出：

```text
CONNECT screenId=18446744073709551615 active=18446744073709551615 main=18446744073709551615
SCREEN_IDS begin=0 end=0 cap=0 extra=0
CONNECT screen=0 token=0 0 0 0
CONNECT_PROBE_EXIT=3
```

即默认/活动/主屏幕 ID 全为 `-1`，屏幕列表为空，connect token 为空。

### 4.4 GetConnectToRenderConnection 不是首因

先前怀疑的 `GetConnectToRenderConnection` 断点从未命中。原因是客户端先查询屏幕 ID 得到 `-1`，后续 token 查询根本没有走到该函数。因此它不是当前首因。

### 4.5 GetRenderService 返回空 sptr

在 `RSRenderServiceClient::GetDefaultScreenId()` 的 `GetRenderService()` 返回点，栈上对象为：

```text
sp_field10=0
sp_field18=0
```

即服务连接中心返回的 `sptr` 对象和引用控制块均为 0。问题在“取得 RenderService 代理”，不在屏幕管理器内部。

### 4.6 实际查询路径与 vtable 目标

- `RSRenderServiceConnectHub::Connect()` 的间接调用目标为：

```text
vtable[+0x20] = libsamgr_proxy.z.so + 0x20c38
```

- 运行地图：

```text
7b43320c38  7b43314000-7b43330000 r-xp 00013000 /lib64/libsamgr_proxy.z.so
```

- `+0x20c38` 是 `non-virtual thunk to SystemAbilityManagerProxy::GetSystemAbility(int)`。
- 在 `IsOnDemandSystemAbility` 返回点观察到 `w0=0`，说明 SA 10 走普通 Get 分支。
- 此前怀疑的同名实现 `+0x18b90` 不是实际目标。

### 4.7 binderfs 失败交易：handle 0 / EINVAL

B 从 binderfs 失败交易日志读到：

```text
call from ... to 0:0 context h7-lab-token-20261121-1 node 0 handle 0 ... ret 29189/-22
```

`29189` 对应 H7 binder 扩展错误号，负值为 `-22 (EINVAL)`。据此 B 的判断是：

> 客户端调用目标为 `handle 0/node 0`，请求没有到达 `SystemAbilityManagerStub::OnRemoteRequest`；首要故障是 H7 客户端没有通过实验室 Binder 节点得到有效 context manager。

同时，新分配的普通节点 `/dev/binderfs/h7-lab-token-20261121-2`（设备号 `484:6`）没有在 binderfs 日志中产生对应 transaction，进一步被解释为“客户端未正确绑定到预期节点”。

### 4.8 对话 B 的收尾与失败重试

B 把上述结论、恢复出的 SAMgr 符号（`OnRemoteRequest 0x96754`、`GetSystemAbilityInner 0x910b8`、`CheckSystemAbilityImmeInner 0x8ecb8`、`CheckSystemAbilityInner 0x90d94`）和下一步写入：

- `outputs/reports/H7-RS-PROXY-SAMGR-CONTINUATION-20261121.md`
- `AGENT_HANDOFF.md` 第 17 节

随后同一线程的三次重试：

1. `Model not found: deepseek-flash`（failed）；
2. 两次 `interrupted`。

因此对话 B 没有继续做设备实验，也没有产出新的实机轮次。

### 4.9 对话 B 的结论边界

B 正确地把问题从屏幕管理器推进到 Binder/代理层，并给出了可复现的断点与 vtable 证据。但 B 的“请求未到达 OnRemoteRequest”结论在对话 C 被推翻：C 用同一节点的 transaction log 证明请求到达了 SAMgr，并通过了 token 与 handler 查找。

---

## 5. 对话 C：Binder 已通，阻塞转到权限门（2026-11-21 晚）

### 5.1 接手动作

C 继承 A、B 的报告与脚本，先做只读核对，避免重复：

- 读取 `AGENT_HANDOFF.md`、`H7-RS-PROXY-SAMGR-CONTINUATION-20261121.md` 与 `h7-live-*` 日志；
- 确认设备仍为 4.3 正常开机，未重启；
- 确认宿主 samgr 942、composer 1194 存活；
- 不创建/卸载 binderfs，只使用 `h7-lab-token-20261121-2`。

### 5.2 证明两端使用同一 binder device

最新有效轮次（`outputs/reports/h7-live-checkimme-20261121`）：

- SAMgr 子进程 PID 6498；
- client PID 6710；
- 两者 binder FD 均指向：

```text
/data/local/tmp/h7-composer-wrapper-20261114/dev/binder
```

- contexts 文件两行均为：

```text
context h7-lab-token-20261121-2
```

这一步推翻了 B 的“客户端未绑定到预期节点”假设：两端不仅路径一致，设备与 context 也一致。

### 5.3 transaction 证明请求到达 SAMgr

同一轮 transaction log：

```text
call  from 6710:6710 to 6498:0 context h7-lab-token-20261121-2 node 814920 handle 0 size 68:0 ret 0/0
reply from 6498:6498 to 6710:6710 context h7-lab-token-20261121-2 node 0 handle -1 size 4:0 ret 0/0
```

含义：

- 调用方 6710，目标进程 6498；
- 目标 node 814920，handle 0；
- 请求 68 字节，返回 0/0；
- 服务端回了 4 字节，返回 0/0。

因此请求**确实到达** SAMgr，并且 SAMgr 给出 reply。B 记录的 `-22` 与本轮 `0/0` 不是同一笔交易（至少不是同一路径）；不能再用它推断当前轮“Binder 完全不通”。

### 5.4 interface token 与 handler map 均通过

- 在 token accepted 断点观察到 `x21` 为 request code；
- handler lookup hit 断点命中，说明 interface token 校验通过、handler map 查找命中；
- 实际 request code：

```text
x8 = 0xc
```

即 `12`，对应 `CheckSystemAbilityImmeInner`。

### 5.5 静态分析：权限门位置

函数 `CheckSystemAbilityImmeInner` VA `0x8ecb8`：

```asm
0x8ed10  lsr w8, w0, #0x18       ; w0 = requested SA id
0x8ed2c  bl  0x8e748             ; CheckGetSAPermission(saId)
0x8ed30  tbz w0, #0, 0x8ee40     ; permission denied -> 0x8ee40
0x8ed34  ...                     ; continue SA lookup
```

`CheckGetSAPermission` VA `0x8e748`：

- 内部调用 `0xad0d0`；
- 返回值保存到 `w20`；
- 尾部：

```asm
0x8e84c  cmp w20,#0
0x8e850  cset w0,eq
```

因此：

- `w0 == 1`：允许继续；
- `w0 == 0`：进入 `0x8ee40` 拒绝路径。

### 5.6 字节序更正

此前交接文档对 `0x8ed10` 原始字节的描述有误。实际为：

| VA | 文件偏移 | 原始字节 | tracer `H7_BP_ORIGINAL` |
|---|---|---|---|
| `0x8ed10` | `0x8dd10` | `08 7c 18 53` | `53187c08` |
| `0x8ed30` | `0x8dd30` | `80 08 00 36` | `36000880` |

该更正直接影响探针的断点校验；不修正会导致断点命中被误判。

### 5.7 本轮新增探针

生成器：`work/stage_samgr_permission_probes.py`  
源文件：`work/composer-probe-root/system/bin/samgr-permission-diagnostic`  
源 SHA-256：

```text
63318af1e34116660928b63b3b075b4af5cf375e55376b2221f073b5585398e7
```

| 产物 | SHA-256 | 用途 |
|---|---|---|
| `samgr-said-entry-probe` | `652eee4975f436a239fc0375c14d4510e3d046266580af5c38b7e99e0c897853` | 在 `0x8ed10` 观察 requested SA id |
| `samgr-permissionbranch-entry-probe` | `0c0c5b957417b004c805d53021bcee2ef21090ecb6cd8f44d8e054551a349665` | 在 `0x8ed30` 观察 permission result |
| `samgr-permission-nop` | `90dd9f059912085ba9f14ad3313dd4c6dd211a8f2f25ea9c1e38a5cc00dd3881` | 将 `0x8ed30` 改为 NOP，实验性强制绕过权限门 |

清单：`outputs/reports/H7-SAMGR-PERMISSION-PROBES.json`。

### 5.8 runner 补丁状态

`work/run_samgr_permission_device.sh` 已加入三个 phase：

```text
samgr-said-step
samgr-permissionbranch-step
samgr-permission-nop-connect
```

并加入：

- composer trace library 选择；
- SAMgr source 选择；
- SHA 输出；
- SAMgr 早期 tracer 启动；
- 主运行条件；
- client 探针执行；
- 最终 `grep` 输出。

早期断点参数：

```text
samgr-said-step:
  H7_MULTITHREAD=1
  H7_BP_ORIGINAL=53187c08
  log=<root>/samgr-said-probe.log

samgr-permissionbranch-step:
  H7_MULTITHREAD=1
  H7_BP_ORIGINAL=36000880
  log=<root>/samgr-permissionbranch-probe.log
```

当前 runner SHA-256：

```text
B3D8774D9A7815F39D446A1FC54506A75456FCC2FB421BBA3962EF166D83D73E
```

**注意：补丁已写入，但尚未推送探针、尚未在设备上运行、尚未做 shell 语法/实机验证。**

### 5.9 本轮实际结论

- Binder FD、设备、context 一致；
- 请求到达 SAMgr；
- interface token 与 handler lookup 通过；
- request code 12 已确认；
- 失败点在 `CheckSystemAbilityImmeInner` 的权限/SA 查询/reply 处理；
- `0x8ed30` 的 `w0` 值仍未知；
- 因此“权限门是否唯一阻塞点”仍未验证。

### 5.10 暂停时状态

用户于 2026-11-21 22:54 将 goal 置为 paused。C 随即停止设备操作，未推送探针、未运行 phase、未改动设备。本文档是暂停后的整理产物。

---

## 6. 关键证据索引

### 6.1 对话 A 的主要证据

| 主题 | 文件 | 结论 |
|---|---|---|
| H7 init 首次跑通 | `outputs/reports/H7-BRINGUP-MILESTONE-20261108.md` | 5 分区挂载、switch_root、二阶段 init |
| 项目全景与 bbox | `outputs/reports/PROJECT-KNOWLEDGE-20261114.md` | 两类 AP_S_PANIC、h7lab、SELinux 绕过 |
| 迭代方法 | `outputs/reports/H7-ITERATION-FEASIBILITY-20261114.md` | Android chroot 实验室可行性 |
| 实验室 P1/P1.1 | `outputs/reports/H7-LAB-P1-20261114.md`、`H7-LAB-P1.1-20261114.md` | 私有 namespace、binderfs、H7 init |
| composer 注册 | `outputs/reports/H7-COMPOSER-REGISTRATION-20261114.md` | DRM 枚举、VDI 热插拔、SAMgr/参数 |
| 触摸设备 | `outputs/reports/H7-TOUCH-DEVICE-20261115.md` | event2、坐标范围、SA 3101 配置 |
| 独立技术审查 | `outputs/reports/H7-INDEPENDENT-TECHNICAL-REVIEW-20261115.md` | 路线与风险复核 |
| 目标状态长文 | `outputs/reports/H7-GOAL-STATUS-20261115.md` | 各阶段流水与边界 |

### 6.2 对话 B 的主要证据

| 主题 | 文件 |
|---|---|
| 交接报告 | `outputs/reports/H7-RS-PROXY-SAMGR-CONTINUATION-20261121.md` |
| ProcessScreenConnected 有效轮 | `outputs/reports/H7-PROCESS-STEP-ALIVE-DEVICE-20261121.log` |
| 同轮客户端 | `outputs/reports/H7-PROCESS-STEP-ALIVE-CLIENT-DEVICE-20261121.log` |
| vtable 目标与地图 | `outputs/reports/H7-CLIENT-VTABLE-TARGET-MAP-20261121.log` |
| binderfs 失败交易 | `outputs/reports/H7-BINDERFS-FAILED-TRANSACTIONS-20261121.log` |
| binderfs 交易 | `outputs/reports/H7-BINDERFS-TRANSACTIONS-20261121.log` |

### 6.3 对话 C 的主要证据

| 主题 | 文件 |
|---|---|
| 最新有效轮完整目录 | `outputs/reports/h7-live-checkimme-20261121/` |
| binder fd | `h7-live-checkimme-20261121/binder.fd` |
| 两端 context | `h7-live-checkimme-20261121/contexts.txt` |
| 交易日志 | `h7-live-checkimme-20261121/transaction_log.txt` |
| 客户端失败输出 | `h7-live-checkimme-20261121/client.log` |
| SAMgr 进程状态 | `h7-live-checkimme-20261121/sam.state` |
| 探针清单 | `outputs/reports/H7-SAMGR-PERMISSION-PROBES.json` |
| 早期入口探针 | `outputs/reports/h7-live-entry-20261121d/` |

### 6.4 关键哈希

| 对象 | SHA-256 |
|---|---|
| 供体 Base ZIP | `6b9be1059bd4c1789c9699a3a91b0a971aa2c155f91bf310e28e315e2be7f278` |
| 内核 Image.gz（compilecheck） | `3e9b48c1ae49bae8d2609e6fc1cf8ae29b2bf0a74e42e2e94938e54a4115e984` |
| DBY composer 最终构建 | `c96522d454de66d6c95b67c1814b9e858aa8c36aabcc18a62386a1e5f2f51f84` |
| 自绘 OOBE 镜像（非 H7 证据） | `9bcdc65c8db6c7adcd6e081a0e2e2c198db24b02e4718e09507c76df55bfb8ac` |
| SAMgr 诊断源 | `63318af1e34116660928b63b3b075b4af5cf375e55376b2221f073b5585398e7` |
| SA id 探针 | `652eee4975f436a239fc0375c14d4510e3d046266580af5c38b7e99e0c897853` |
| 权限分支探针 | `0c0c5b957417b004c805d53021bcee2ef21090ecb6cd8f44d8e054551a349665` |
| 权限 NOP 实验体 | `90dd9f059912085ba9f14ad3313dd4c6dd211a8f2f25ea9c1e38a5cc00dd3881` |
| 当前 runner | `B3D8774D9A7815F39D446A1FC54506A75456FCC2FB421BBA3962EF166D83D73E` |
| tracer 源码 | `623934d3a84a5bb49532d9fd7145f2802f81408f476b7d1d522ea98d81da7752` |

---

## 7. 已推翻或需要降级的结论

研究过程中有多条“当时看起来成立、后来被证据推翻”的判断。后续接手者应先读这一节，避免重复错误。

| # | 旧结论 | 现状 | 依据 |
|---|---|---|---|
| 1 | 请求在 Binder 层失败，未到达 SAMgr | **已推翻**：请求到达 SAMgr，token/handler 均通过 | C 的 68 字节 call + 4 字节 reply |
| 2 | 客户端未绑定到新节点 | **已推翻**：两端 fd/设备/context 一致 | `binder.fd`、`contexts.txt` |
| 3 | 屏幕管理器是首因 | **已降级**：ProcessScreenConnected 已执行，服务存活 | B 的有效轮 |
| 4 | GetConnectToRenderConnection 是首因 | **已推翻**：该函数从未被调用 | B 的断点从未命中 |
| 5 | 断点命中即证明函数执行完 | **已推翻**：旧追踪器未恢复 brk，线程停在入口 | B 的追踪器修正 |
| 6 | 旧节点 UID 5555 注册 EPERM 证明 SELinux 拒绝 | **已降级**：新节点首次注册成功，旧节点已有不同 UID 管理器 | 484:5 实测 |
| 7 | 参数 socket ready = ready 参数已发布 | **已推翻**：SetParameter 仍返回权限错误 | 多轮 `-14700103/-14700104` |
| 8 | 二阶段 init 只差 param 驱动 | **已降级**：还缺 binder/access_token_id/bbox/dma_heap 等接口 | kmsg 与源码核对 |
| 9 | `0x8ed10` 原始字节描述 | **已更正**：`08 7c 18 53`，tracer 为 `53187c08` | 文件偏移 0x8dd10 |
| 10 | 自绘 OOBE 可作为 H7 证据 | **不可**：它不是真实 H7 组件渲染 | `PROJECT-KNOWLEDGE` 第 4 节 |
| 11 | SA 10 插入日志 = 客户端可用 | **不可**：插入与客户端取得对象是两件事 | B/C 的失败轮 |

---

## 8. 风险、边界与工程教训

### 8.1 设备级风险

- **binderfs 是雷区**：创建/卸载会触发原厂内核 refcount 下溢 panic。只能复用 `h7-lab-token-20261121-2`。
- **禁止按名字杀进程**：Android 自身也有 `samgr`；误杀会导致系统重启。只能按已核实的 PID 与 `/proc/<pid>/root` 清理实验进程。
- **mount namespace 必须私有传播**：否则实验挂载泄漏到 Android，清理时可能再次重启。
- **断点时序敏感**：多线程/延迟附着的轮次可能让 RenderService 在 SA 10 前退出（exit 0/170/132），这类轮次不能作为服务失败证据。

### 8.2 证据级风险

- 软件断点会改变被测流程；只有“无 FAULT、SA10_READY=1、RENDER_ALIVE_AFTER_CLIENT=1”的轮次可用。
- 库装载基址不同，不能把不同轮次的调用栈拼成同一进程的完整栈。
- 私有 chroot 内的 SELinux/libselinux 补丁只用于实验，不能声称宿主已修复。
- 当前无 WSL / 可靠 Windows NDK，不能声称重新编译过 C/C++ 探针；现有探针来自既有工具链或二进制 patch。

### 8.3 权限与安全边界

- 宿主 SELinux 为 enforcing；实验进程域为 `u:r:magisk:s0`，与 H7 `render_service` 预期域不同。
- 不能修改宿主策略；若要验证域假设，只能在私有环境内用 `runcon` 做对照，并记录 `/proc/<pid>/attr/current`。
- 参数服务的 DAC/SELinux 标签初始化仍不完整；“能连接 socket”不等于“有写权限”。

### 8.4 验收边界

- 允许显示与硬件适配不完整，但**必须是真实 H7 组件渲染**。
- 实体触摸必须来自 DBY evdev（event2），ADB 注入只能调试。
- 必须保留同一轮的：
  - 真机面板画面（拍照/截屏，需能证明是物理面板）；
  - H7 渲染侧日志/缓冲区/合成证据；
  - 输入事件与界面状态变化的前后帧。

---

## 9. 恢复后的下一步

以下顺序按“最小风险、最大信息增益”排列。目标恢复前不应执行。

### 第 1 步：推送并校验探针

```powershell
& 'D:\Program Files\platform-tools\adb.exe' push `
  'D:\MatePad11\HarmonyOS7-DBY-W09\work\composer-probe-root\system\bin\samgr-said-entry-probe' `
  /data/local/tmp/h7-samgr-said-entry-probe

& 'D:\Program Files\platform-tools\adb.exe' push `
  'D:\MatePad11\HarmonyOS7-DBY-W09\work\composer-probe-root\system\bin\samgr-permissionbranch-entry-probe' `
  /data/local/tmp/h7-samgr-permissionbranch-entry-probe

& 'D:\Program Files\platform-tools\adb.exe' push `
  'D:\MatePad11\HarmonyOS7-DBY-W09\work\composer-probe-root\system\bin\samgr-permission-nop' `
  /data/local/tmp/h7-samgr-permission-nop
```

随后 `su -c "chmod 0755 ..."`，逐项核对 SHA-256 与 `H7-SAMGR-PERMISSION-PROBES.json` 一致。

### 第 2 步：跑 `samgr-said-step`

使用 `work/capture_live_samgr_get.sh`，输出到 `/data/local/tmp/h7-live-capture`，运行后立即 pull 到：

```text
outputs/reports/h7-live-said-20261121/
```

目标：确认 `0x8ed10` 处 `w0` 是否为 SA id `10`。

### 第 3 步：跑 `samgr-permissionbranch-step`

目标：确认 `0x8ed30` 处 `w0`：

- `w0 == 1`：权限放行，失败在后续 SA 查找/reply；
- `w0 == 0`：权限检查拒绝，进入 `0x8ee40`。

注意：SAMgr 启动时可能触发多次 code 12，需结合输出顺序与客户端 PID 找到 SA10 那一次。

### 第 4 步：若权限结果为 0，跑 `samgr-permission-nop-connect`

该 phase 使用 NOP 后的私有 SAMgr，测试是否可以得到非空 RenderService token。

- 若得到 token：权限门是主要阻塞点，继续第 5 步之前先设计“不修改宿主策略”的合规身份方案；
- 若仍无 token：权限不是唯一阻塞点，回到 SA 查找/reply 路径继续定位。

### 第 5 步：权限拒绝原因排查

静态分析：

```powershell
python D:\MatePad11\HarmonyOS7-DBY-W09\work\disasm_samgr.py 0xad0d0 0x300
python D:\MatePad11\HarmonyOS7-DBY-W09\work\disasm_samgr.py 0xac900 0x200
```

并在 capture 脚本中补充：

```sh
cat /proc/$SAM/attr/current
cat /proc/$CLI/attr/current
```

测试现有策略是否允许：

```sh
runcon u:r:render_service:s0 id
```

只在私有环境测试，不改变宿主进程标签。

### 第 6 步：权限打通后的验收链

1. `GetRenderService()` 返回非空；
2. `GetSystemAbility(10)` 到达 handler 并返回非空 remote object；
3. `GetConnectToRenderToken(0)` 非空；
4. H7 RenderService 产生 buffer/layer；
5. DBY composer 收到 `CLIENT_BUFFER/LAYER_BUFFER/PREPARE/SET_MASTER/ADDFB/PRESENT`；
6. 面板出现真实 H7 页面；
7. 实体手指触摸 event2，界面状态改变；
8. 保存前后帧、H7 渲染日志、输入事件。

### 第 7 步：文档修正

`AGENT_HANDOFF.md` 第 17 节仍有过时结论：

> 请求在 Binder 层失败，没有到达 SystemAbilityManagerStub::OnRemoteRequest

应改为：

- Binder FD/context 一致；
- transaction 已到达 SAMgr；
- code 12 已通过 interface token 和 handler lookup；
- 当前阻塞在 `CheckSystemAbilityImmeInner` 的权限/查询或 reply 处理。

---

## 10. 验收判定

截至本报告生成时间：

```text
真实 H7 组件渲染的界面显示在 DBY 面板：否
实体触摸改变该界面状态：否
同轮真机画面 + H7 渲染 + 输入证据：否
```

因此目标**不能标记完成**。当前成果属于“底层链路已打通到 SAMgr 权限门”，距离验收还差：

1. 通过权限门并取得 RenderService proxy；
2. 取得 connect token 与屏幕 ID；
3. 完成首帧 buffer 到 DBY composer/KMS 的交接；
4. 启动 H7 输入服务并完成实体触摸闭环。

---

## 附录 A：三对话状态明细

| 对话 | 线程 ID | 有效输出 | 失败/中断 | 备注 |
|---|---|---|---|---|
| A | `01a1b579-8760-7211-b828-9d1487bc5f20` | 多轮完整实验与报告 | 无（历史长线程） | 项目主体，约两周 |
| B | `01a1fdb5-688e-7163-bcbe-30092a828f10` | 1 个完成回合 | 3 次（1 failed + 2 interrupted） | 失败原因 `Model not found: deepseek-flash` |
| C | `01a1fe54-6d59-7b13-abbe-e9c2ff440b61` | 本轮研究报告 | 无 | 用户已暂停 goal |

## 附录 B：关键报告索引

- [H7-BRINGUP-MILESTONE-20261108.md](../10-milestones/H7-BRINGUP-MILESTONE-20261108.md)
- [PROJECT-KNOWLEDGE-20261114.md](PROJECT-KNOWLEDGE-20261114.md)
- [H7-ITERATION-FEASIBILITY-20261114.md](H7-ITERATION-FEASIBILITY-20261114.md)
- [H7-LAB-P1-20261114.md](../90-chronology/H7-LAB-P1-20261114.md)
- [H7-LAB-P1.1-20261114.md](../90-chronology/H7-LAB-P1.1-20261114.md)
- [H7-COMPOSER-REGISTRATION-20261114.md](../90-chronology/H7-COMPOSER-REGISTRATION-20261114.md)
- [H7-TOUCH-DEVICE-20261115.md](../10-milestones/H7-TOUCH-DEVICE-20261115.md)
- [H7-INDEPENDENT-TECHNICAL-REVIEW-20261115.md](H7-INDEPENDENT-TECHNICAL-REVIEW-20261115.md)
- [H7-GOAL-STATUS-20261115.md](../90-chronology/H7-GOAL-STATUS-20261115.md)
- [H7-RS-PROXY-SAMGR-CONTINUATION-20261121.md](../90-chronology/H7-RS-PROXY-SAMGR-CONTINUATION-20261121.md)
- H7-SAMGR-PERMISSION-PROBES.json（本地材料：`outputs/reports/H7-SAMGR-PERMISSION-PROBES.json`；公开包未收录）
- [AGENT_HANDOFF.md](<D:/MatePad11/HarmonyOS7-DBY-W09/AGENT_HANDOFF.md>)

## 附录 C：术语表

| 术语 | 含义 |
|---|---|
| SA 10 | H7 RenderService 的系统能力 ID |
| SA 3101 | H7 multimodalinput（输入服务）的系统能力 ID |
| SA 5100 | H7 HDF 设备管理器（hdf_devmgr）的系统能力 ID |
| `CheckSystemAbilityImmeInner` | SAMgr 处理同步 SA 查询的入口，request code 12 |
| `CheckGetSAPermission` | SAMgr 查询前权限检查，返回 1 放行 / 0 拒绝 |
| VDI | Vendor Display Interface，DBY 侧显示接口原型 |
| h7lab | Android 内私有 chroot H7 实验室 |
| bbox | Huawei blackbox，保存 panic 前 kmsg |
| `h7-lab-token-20261121-2` | 当前唯一允许复用的 binderfs 节点，`0x1e4:6` |

---

*本报告由项目内三个对话的线程记录、74 份 Markdown 报告、关键日志与 SHA-256 清单交叉整理；结论以项目内原始证据为准。*

