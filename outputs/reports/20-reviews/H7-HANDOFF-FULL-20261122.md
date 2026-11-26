> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

> **ABI 更正：本报告的 VDI 四/六参数推断已被实际服务调用推翻。当前 CreateLayer 三参数、SetLayerBuffer 四参数，见窗口/compositor 里程碑。**

# DBY-W09 × HarmonyOS 7 完整交接报告（对话 A/B/C + 本轮 26 轮）

生成时间：2026-11-22 08:20（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
覆盖范围：Codex 对话 A、B、C（2026-11-07 → 11-21）+ 本对话（2026-11-21 深夜 → 11-22 08:10，共 26 轮）
当前状态：**目标未达成**（面板无 H7 画面、触摸未开始）；goal 已标记 blocked，等待用户决策。

---

## 0. 一页结论

### 0.1 已经做到什么（全部有实测证据）

| 层面 | 结论 | 关键证据 |
|---|---|---|
| 供体 | H7（WKI-W10 `207.0.0.109(SP6)`）已固定并完成整包/组件哈希校验 | 整包 SHA-256 `6b9be105…`（对话 A） |
| 启动通道 | recovery 自定义 initrd 可挂载 5 个供体 EROFS、`switch_root`、执行 H7 二阶段 init，且每轮自动回 Android | `H7-BRINGUP-MILESTONE-20261108.md`（对话 A） |
| 内核 | 原厂 4.19 完整 `compilecheck` 通过，但**不可刷、不可加载 OEM 模块** | CRC/vermagic 全不一致（对话 A） |
| H7 用户态 | libc/库可运行；KGSL + Mesa 离屏渲染 FD650/GLES3.2/红像素正确 | 对话 A |
| 实验室 | Android 内私有 chroot（私有 mount ns + 只读 EROFS + overlay + binderfs），秒级迭代 | 对话 A |
| composer 枚举 | DBY composer 报告 `1600×2560@60`、热插拔、modes；本对话中多轮复现 | `INIT/REG_HOTPLUG/HOTPLUG_REGISTERED/MODES` 四行 trace |
| SAMgr | 专用 binder 节点上注册 context manager、发布 SA 10 | 对话 A/C |
| Binder 通路 | 客户端 code-12 请求确实到达 SAMgr，token 与 handler 均通过 | 对话 C 的 68 字节 call + 4 字节 reply |
| 权限门 | 本对话实测 `0x8ed30` 处 `w0=0`（拒绝）；NOP 后放行 | 本轮 R2/R3 |
| RS 客户端 | 取得 screenId=0、非空 connect token、`RSUIDirector`、`RSUIContext`、display/surface node、attach 全部成功 | 本轮 R3–R9 |
| 服务端建层 | 死循环旁证证明 `CreateNodeAndSurface`、`CreateSurfaceAsProducer`、`CreateSurfaceAsConsumer` **都执行** | 本轮 R17/R18/R20 |
| 客户端 Surface | `node->GetSurface()` 非空，且确认是 `ProducerSurface`（vptr = `_ZTV` + 0x10） | 本轮 R18 |
| HDI 客户端 | `.gnu_debugdata` 解出本地符号，定出 `IDisplayComposerInterface` 虚表槽位 26/35/41/46 | 本轮 R22 |
| VDI ABI | composer VDI 的 `CreateLayer` 改 4 参、`SetLayerBuffer` 改 6 参，生成器加 override，ABI 校验 PASS | 本轮 R24 |

### 0.2 还没有做到什么

| 验收项 | 状态 |
|---|---|
| DBY 面板显示真实 H7 组件渲染的界面 | **未完成**（从未出现首帧） |
| 至少一次实体触摸改变 H7 界面状态 | **未开始** |
| 同轮「真机画面 + H7 渲染 + 输入」证据 | **未完成** |

### 0.3 当前三个真实卡点

```text
卡点 A（RS 不出帧）：RS 的合成循环靠 vsync 驱动。实验室里 composer VDI 的
  CreateVSyncConnection 是返回 -5 的桩，RegDisplayVBlankCallback 加了 Trace 后
  实测 RS 一次都没注册 → 合成线程没有节拍 → 从不调用 CreateLayer/SetLayerBuffer/Commit。

卡点 B（没有提交后端）：原型 VDI 的 Commit 走 DRM，而 DRM master 被 Android composer
  独占，SET_MASTER 实测返回 EINVAL；真机 2.5MB 厂商 VDI 缺 libgralloc_priv.z.so
  （设备上也没有）→ 绑定后 iface=0；fb0 在 host su 下 EACCES、chroot 内 ENOENT。

卡点 C（buffer 服务缺失）：客户端 RequestBuffer 要么挂起、要么收到 4 字节错误；
  带标记的 buffer VDI 里 AllocMem 一次都没被调用 → 申请卡在更上层的
  display buffer HDI 服务，而该服务在实验室里不存在。
```

**本质**：DBY 的厂商显示栈是 QTI HWC，而 H7 的 composer VDI/HDI 期待 Huawei 自己的 HWC 接口；
两者之间需要一个完整桥接（项目历史上的 composer wrapper 只做到枚举）。这不是调试问题，
而是需要补齐缺失的系统服务。

---

## 1. 目标、验收与硬约束（三对话 + 本轮一致）

### 1.1 目标

在 DBY-W09 物理面板上显示由**真实 HarmonyOS 7 系统组件**渲染的界面（开机向导/桌面/其他系统界面），
保留同一轮的真机画面 + H7 渲染证据；随后验证**实体触控**可用。

### 1.2 硬约束

- 禁止杀宿主 `samgr`(942) 与 `composer`(1194)；
- 只用既有 binderfs 节点 `h7-lab-token-20261121-2`（`0x1e4:6`），禁止创建/卸载/销毁 binderfs；
- 禁止刷写、重启、修改分区、修改宿主 SELinux 策略；
- ADB 只用于调试，最终触摸必须实体完成；
- 不得用 HarmonyOS 4.3 画面冒充 H7。

> 历史事故：2026-11-07 创建/卸载 binderfs 触发原厂内核 refcount 下溢 panic，此后固定为"只复用节点"。

### 1.3 设备基线（本轮核对）

- DBY-W09，骁龙 865 / Adreno 650，HarmonyOS 4.3.0.196(C00E100)，Android 12，内核 `4.19.157-perf+`；
- `sys.boot_completed=1`；宿主 samgr 942、composer 1194 存活；
- 26 轮**零刷写、零重启**。

---

## 2. 前三个 Codex 对话（A / B / C）的成果

### 2.1 对话 A（11-07 → 11-21）：从整机移植到首帧链路

线程 `01a1b579-…`。主要产出：

1. **供体固定**：WKI-W10 `207.0.0.109(SP6)`，Base 62 个 + Preload 5 个组件哈希完成，
   整包 SHA-256 `6b9be1059bd4c1789c9699a3a91b0a971aa2c155f91bf310e28e315e2be7f278`。
2. **recovery 通道**：替换 `recovery_ramdisk` 启动自写 initrd，清 BCB + 150s deadman + 自动回 Android；
   5 个供体 EROFS 全挂载、`switch_root`、`exec /bin/init --second-stage` 成功。
3. **内核**：compilecheck 成功（`Image.gz` 22,245,743 B，SHA `3e9b48c1…`），但 11 个原厂 `.ko` 全部 CRC 不一致，
   结论"不可刷、不可加载 OEM 模块"。
4. **H7 用户态 + GPU**：H7 libc + 43 库 + hmos2sweet Mesa，在 4.19 内核上经 KGSL 离屏绘制成功
   （FD650、GLES 3.2、红像素正确）。供体原生 GPU 是 Maleoon（需 `/dev/hvgr0`，DBY 没有）。
5. **h7lab**：Android 内私有 chroot，私有 mount ns + 只读 EROFS + overlay + 私有 binderfs，迭代降到 10–30 秒。
6. **composer / VDI / 面板**：DBY composer wrapper 用供体 `libcomposer` 工厂加载真实 HDI，枚举成功
   （1600×2560@60、热插拔、modes）；另有双 plane KMS 原型（TEST_ONLY → 同步提交）。
   但 RenderService 多次在枚举后以信号 42 退出，**没有真实 Commit/首帧**。
7. **SAMgr / 参数 / HDF**：donor SAMgr 打开专用节点并完成 context manager ioctl；参数服务多轮仍被拒
   （`-14700103/-14700104`）；`hdf_devmgr` 注册 SA 5100 返回 1，SAMgr 记 `AddSystemAbilityInner PERMISSION DENIED`
   → **H7 原生 Surface 的缓冲申请卡在 HDF 管理器**（对话 A 的关键结论）。
8. **输入预研**：`/dev/input/event2` 是手指触摸（X 0–12799，Y 0–20479，恰好 8 单位/像素）；
   WKI 输入配置指向 SA 3101，`sa_main` 在 `CheckSystemAbilityManagerReady` 读到 `-1` 后退出，输入服务未注册。

**对话 A 阶段结论**：能运行 H7 用户态、能离屏渲染、能让 composer 看到面板；
但"取得 SA 10 → connect token → 首帧 → 实体触摸"未成立。

### 2.2 对话 B（11-21 下午）：首帧阻塞收敛到 Binder

线程 `01a1fdb5-…`。主要产出：

1. **修正断点器**：旧追踪器把函数入口改 `brk` 后不恢复原指令，线程停在入口、后续流程根本没跑。
   B 改为 SIGTRAP 后恢复原 4 字节、PEEK/POKE 保留相邻 4 字节、单步后清除待交付 SIGTRAP、
   多线程支持 TRACECLONE。只有 `SA10_READY=1 + RENDER_ALIVE_AFTER_CLIENT=1 + 无 FAULT` 的轮次可用。
2. **`ProcessScreenConnected` 确实执行**（`x1=0` 命中），但客户端仍拿到
   `screenId/active/main = -1`、屏幕列表空、token 空（`CONNECT_PROBE_EXIT=3`）。
3. **`GetConnectToRenderConnection` 从未被调用**（断点 0 命中）——因客户端先查询屏幕 ID 得到 -1，
   后续 token 查询根本没走到那里，所以它不是首因。
4. **`GetRenderService()` 返回空 sptr**（栈上 `sp_field10=0 / sp_field18=0`），问题在"取得 RenderService 代理"。
5. **实际查询路径**：`RSRenderServiceConnectHub::Connect()` 的间接调用目标是
   `libsamgr_proxy.z.so + 0x20c38`（`GetSystemAbility(int)` 的 non-virtual thunk），
   `IsOnDemandSystemAbility` 返回 `w0=0`（走普通 Get 分支）。
6. **binderfs 失败交易**：`to 0:0 ... ret 29189/-22 (EINVAL)`，B 据此判断"请求没到达 SAMgr"。

**对话 B 的结论边界**：B 把问题推进到 Binder/代理层并给出可复现证据，但"请求未到达 OnRemoteRequest"
这一结论**在对话 C 被推翻**。

### 2.3 对话 C（11-21 晚）：Binder 已通，阻塞转到权限门

线程 `01a1fe54-…`。主要产出：

1. **两端同一 binder device**：SAMgr 子进程与 client 的 binder FD 都指向
   `…/dev/binder`，contexts 两行都是 `h7-lab-token-20261121-2` → 推翻 B 的"未绑定到预期节点"。
2. **transaction 证明到达 SAMgr**：`call from 6710 to 6498 node 814920 handle 0 size 68 → reply size 4`。
   B 记录的 `-22` 与这轮 `0/0` 不是同一笔交易，不能再用它推断"Binder 完全不通"。
3. **token + handler 均通过**，request code = `0xc` = 12（`CheckSystemAbilityImmeInner`）。
4. **权限门静态定位**：`CheckSystemAbilityImmeInner`(0x8ecb8) →
   `0x8ed2c bl CheckGetSAPermission`(0x8e748) → `0x8ed30 tbz w0,#0,0x8ee40`（拒绝路径）。
5. **字节序更正**：`0x8ed10` 原字节 `08 7c 18 53`（tracer `53187c08`）；
   `0x8ed30` 原字节 `80 08 00 36`（tracer `36000880`）。
6. **三支探针 + runner 补丁**（`samgr-said-step` / `samgr-permissionbranch-step` / `samgr-permission-nop-connect`）
   已写入但**用户把 goal 置 paused，未推送、未运行**。

**对话 C 暂停时状态**：`0x8ed30` 的 `w0` 值仍未知，因此"权限门是否唯一阻塞点"未验证。

---

## 3. 本轮（第四段研究，26 轮）做了什么

> 26 轮按主题分五段，每段只列"结论 + 证据位置"。

### 3.1 第 2–8 轮：打通权限门 → 拿到 token → 自研 RS 客户端到 RSSurface

- `0x8ed30` 实测 `w0=0`（拒绝）；NOP 后 code-12 回复由 4 字节变 `28:8` 并带 SA10。
- 客户端取得 `screenId=0`、`MODE0 1600x2560@60`、非空 token。
- ABI 逆向（关键且可复用）：
  - `sptr<>` 与 `shared_ptr<>` 参数**按间接（指针）传递**；
  - `GetConnectToRenderToken`、`RSUIDirector::Create`、`RSSurfaceNode::Create`、`ExtractRSSurface`、
    `GetSurface` 均通过 **x8 (sret)** 返回；
  - `RSSurfaceNode::Create` 的 config 必须**全零**（否则 std::string 长模式标志导致 SIGSEGV）。
- `RSSurface` 运行时虚表（base 库）：slot4 = `RequestFrame`(0x8ce0c4)，slot5 = `FlushFrame`(0x8ce4f4)，
  slot9 = `GetRenderContext`。
- 得到 `node_surface` 非空，但 `RequestFrame` 返回空帧，且 `vtable9=0`。

### 3.2 第 9–12 轮：补齐 RenderContext 与 display node，定位 `+0x40`

- `RSDisplayNode::Create(config 32B, shared_ptr<RSUIContext>, sret)` ABI 修正后 display node 创建成功。
- `RenderContext::Create()` 在实验室可用；`SetRenderContext` 后 `GetRenderContext` 非空。
- 但 `RequestFrame` 在 `0x8ce178` 检查 `this+0x40`（native window）为空 → 返回空帧。
- 用节点 Surface 重新构造 `RSSurfaceOhosGl`，native window 仍为 0。

### 3.3 第 13–17 轮：DRM 能力更正 + 服务端断点 → 死循环旁证（关键转折）

- **更正**：上一轮"DRM 不可用"是我探针 bug——arm64 没有 `open`，syscall 56 是 `openat`，参数错位得到 EFAULT。
  修正后 lab 内 `DRM_OPEN/DUMB_CREATE/MAP_DUMB/PRIME_TO_FD` 全部成功；只有 `mmap(dma-buf fd)` 返回 EACCES。
- 据此把 buffer VDI 从 `mmap(dma-buf fd)` 改为 `CREATE_DUMB → MAP_DUMB → mmap(card0, offset)`，PRIME fd 仅用于共享。
- 加 `VDI_ALLOC_CALLED` 标记后实测 **0 次调用** → RS 从未为我们的节点申请缓冲区。
- 服务端断点（`CreateNode`/`RSRenderService::Init`）全 0 命中，但对照点 `Init` 也 0 命中 → **tracer 对 RS 不可信**。
- **改用死循环旁证（`b .`）**：
  - `RSRenderService::Init` → RS 起不来（方法有效、补丁库确实加载）；
  - `RSRenderPipelineAgent::CreateNode` → 客户端正常跑完（未被调用）；
  - **`RSRenderPipelineAgent::CreateNodeAndSurface` → 客户端卡死（exit 124）→ 服务端确实执行**。
  - 这**推翻了第 14/15 轮"命令没到服务端"的误判**。

### 3.4 第 18–21 轮：生产者身份 + RequestBuffer 阻塞 + 找到 HdiDevice

- `Surface::CreateSurfaceAsProducer` 与 `CreateSurfaceAsConsumer` 均被执行（死循环旁证）。
- 节点 Surface 身份：运行时 vptr = `_ZTVN4OHOS15ProducerSurfaceE` + 0x10 → **确实是 ProducerSurface**。
- 直接调 `ProducerSurface::RequestBuffer(1600×2560, RGBA8888)` **阻塞**；给 timeout=3000 仍阻塞；
  另有一轮收到 4 字节错误回复 → 同一调用在不同轮表现不同（环境前置状态差异）。
- `BufferRequestConfig` 布局按上游源码核实无误（width/height/strideAlignment/format/usage/timeout）。
- 找到 `libcomposer.z.so` 里的 `HdiDeviceImpl::{CreateLayer,SetLayerBuffer,Commit}`，但
  `HdiDevice::GetInstance()` 在独立进程里 SIGSEGV。

### 3.5 第 22–26 轮：HDI 客户端打通 → VDI ABI 修正 → 上屏仍被环境卡死

- 改用 `IDisplayComposerInterface::Get(bool)`（`composer_wrapper_probe` 验证过可用）；
  从其 `.gnu_debugdata`（xz 压缩符号表）解出本地符号，dump 虚表后确定槽位：
  **26 = Commit(displayId, int32_t&)**、**35 = CreateLayer(displayId, LayerInfo&, zorder, &layerId)**、
  **41 = SetLayerZorder**、**46 = SetLayerBuffer(display, layer, BufferHandle*, fenceFd, usage, damages)**；
  `LayerInfo` = `+0 width, +4 height, +8 type, +12 bpp, +16 pixFormat`。
- 首次上屏探针：接口/缓冲区/填充都成功，但 `create_layer ret=-1`、其余 `-4`（NOT_SUPPORT）。
- 发现**原型 VDI 的 ABI 与 H7 调用不一致**（原型 3 参/4 参 vs H7 4 参/6 参），
  修正 `composer_dby.cpp` 并在 `tools/gen_composer_abi.py` 加 override（否则生成器会用 Samsung H6 旧签名覆盖），
  ABI 校验 PASS（build SHA `6b185dee…`，trace 版 `2e46aa94…`）。
- 但独立进程的 HDI 客户端仍在 `CreateLayer` 内 SIGSEGV，VDI 入口 Trace `CREATE_LAYER_ENTER` **一次未打印**
  → 崩溃发生在 impl 内部（composer 服务只在 RS 进程内，跨进程拿不到）。
- 在 VDI 的 `RegDisplayVBlankCallback` 加 Trace：**RS 一次都没注册 vblank**；
  composer trace 永远只有 `INIT/REG_HOTPLUG/HOTPLUG_REGISTERED/MODES`。
- 单独调 `Commit` 返回 `-4`（impl 侧，未到 VDI）。

### 3.6 已排除的通道（都有实测）

| 通道 | 结果 |
|---|---|
| 真机厂商 VDI（2.5 MB，`userspace-audit`） | 缺 `libgralloc_priv.z.so`（设备上也没有）→ `iface=0` |
| 直连 DRM / KMS | `SET_MASTER` = EINVAL（master 被 composer 独占） |
| `/dev/graphics/fb0` | host su `EACCES`；chroot 内 `ENOENT`（未 bind） |
| 独立进程驱动 composer | 服务在 RS 进程内，所有调用 `-4` 或崩溃 |
| 整库替换 `libhilog` 读服务端 dict 日志 | RenderService 启动即 SIGSEGV(139) |

---

## 4. 已推翻或必须降级的结论（接手者先读）

| # | 旧结论 | 现状 | 依据 |
|---|---|---|---|
| 1 | 客户端建层命令没有到达服务端（本轮 R14/R15） | **已推翻**：`CreateNodeAndSurface` 确实执行 | R17 死循环旁证 |
| 2 | lab 内 DRM 不可用（`EACCES`） | **已推翻**：是我探针 `open`/`openat` 用错；DRM 实际可用 | R13 |
| 3 | 节点 Surface 不是 ProducerSurface | **已推翻**：vptr = ProducerSurface 虚表 +0x10 | R18 |
| 4 | 整库替换 libhilog 可读服务端日志 | **已推翻**：RS 启动即崩 | R12 |
| 5 | tracer 断点可用于 RS 服务端 | **已推翻**：连必然执行的 Init 都 0 命中 | R16 |
| 6 | `BufferRequestConfig` 布局可能填错 | **已推翻**：与上游源码一致 | R19 |
| 7 | 请求在 Binder 层失败（对话 B） | **已推翻**：请求到达 SAMgr，token/handler 通过 | 对话 C |
| 8 | 客户端未绑定到新节点（对话 B） | **已推翻**：两端 fd/设备/context 一致 | 对话 C |
| 9 | `GetConnectToRenderConnection` 是首因（对话 A） | **已推翻**：该函数从未被调用 | 对话 B |
| 10 | 权限门 `w0` 未知（对话 C 暂停时） | **已补测**：`w0=0`（拒绝），NOP 后放行 | 本轮 R2 |
| 11 | 自绘 OOBE 可作为 H7 证据 | **不可**：不是真实 H7 组件渲染 | 项目知识 |
| 12 | SA 10 插入日志 = 客户端可用 | **不可**：插入与取得对象是两件事 | 对话 B/C |

---

## 5. 抉择项（需要用户拍板）

### 选项 1：先查供体里是否本来就有 VSync / display buffer 服务（推荐先试）

我们一直说"服务不存在"，更准确的说法是**没 stage 进 chroot**。

- **做什么**：在供体镜像里找 `display_buffer_service`、`display_composer_service`、vsync 相关的服务端可执行文件
  与 HDF 配置（`/vendor/bin`、`/vendor/etc/hdf`、`*.hcs`），补进 chroot 并接入 RS。
- **代价**：纯离线查找 + 搬运，**不需要放宽任何约束**；1–2 轮可出结论。
- **成功收益**：卡点 A 与 C 同时消失，链路直接推进到 `CreateLayer/Commit`，才需要面对卡点 B。
- **风险**：若供体里确实没有（H7 是把这些服务合进 RS 或 vendor 库），则得到确定答案，转选项 2/3。

### 选项 2：放宽"不杀 composer"，用 recovery / preinit 窗口

- **做什么**：在没有 Android composer 抢 DRM master 的窗口里，用 KMS 路径直接上屏
  （项目历史 `dby_vdi_selftest` 与双 plane 原型就是这么跑的）。
- **代价**：需要你明确豁免"不杀 composer"；仍要解决 vsync/buffer（选项 1），否则只有"我们自己的帧"。
- **收益**：最快拿到**面板上真实可见的画面**。
- **风险**：违反原约束；需要额外的回滚保障。

### 选项 3：换目标口径 —— "H7 渲染库出图 + 我们提交"

- **做什么**：用 H7 的 Skia（`lib2d_graphics`）离屏渲染一帧，再经可选路径（recovery KMS 或其它）上屏。
- **收益**：能交付"面板上有 H7 渲染的图像"，工程可控。
- **代价**：不是"H7 RS 合成器"出的画面，需要你确认口径可接受。

### 选项 4：正统但最重 —— 走 H7 内核/HDF

- 仓库已有 `work/h7-guest/kernel66`（H7 内核 6.6 含 HDF 显示栈）。
- 这是让 H7 composer/vsync/buffer 服务真实存在的唯一"正统"做法，但属于数量级更大的工程，
  且与"不刷写/不重启"直接冲突。

### 我的建议

**先做选项 1**（零约束成本、1–2 轮），拿到"服务到底有没有"的确定答案；
若没有，再在选项 2 与选项 3 之间按你对"必须 H7 合成"的坚持程度选一个。

---

## 6. 现场状态与产物

### 6.1 设备

- 零刷写、零重启；`sys.boot_completed=1`；宿主 samgr(942)/composer(1194) 存活。
- 实验室各实验库已回滚：`$ROOT/lib64/libsurface.z.so` = staging 原始 SHA `012d4cfd…`；
  `h7-local-render-service.so` = 原始 `librender_service.z.so`（SHA `63d8e82f…`）；
  `h7-dby-composer-vdi.so` / `-trace.so` = 原型构建（`ac5e8197…` / `dd47b68a…` 之后又更新为 ABI 修正版）。

### 6.2 关键文件

| 类别 | 路径 |
|---|---|
| 分轮报告 | `outputs/reports/H7-DISPLAY-ROUND{2..26}-20261122.md` |
| 三对话总结 | `outputs/reports/H7-THREE-CONVERSATION-RESEARCH-REPORT-20261121.md` |
| 交接主文档 | `AGENT_HANDOFF.md`（第 18–44 节为本轮） |
| 证据目录 | `outputs/reports/h7-frame-probe-{1..28}-20261122/`、`h7-present-*`、`h7-drm-probe-*`、`h7-composer-vtable*` 等 |
| 跑轮驱动 | `work/run_lab2.ps1`、`work/run_lab_phase.ps1`、`work/run_samgr_permission_device.sh` |
| RS 客户端探针 | `work/h7_rs_frame_probe.cpp`（+ `build_h7_rs_frame_probe.sh`） |
| DRM 探针 | `work/h7_drm_probe.c`（dumb/PRIME/SET_MASTER） |
| HDI 虚表探针 | `work/h7_composer_vtable.cpp` |
| 上屏探针 | `work/h7_composer_present.cpp` |
| HDI 符号表 | `work/hdi.funcs.txt`（从 `.gnu_debugdata` 解出） |
| VDI 原型 | `work/graphics-vdi/prototype/`（composer/buffer VDI，已修 ABI 与 mmap 路径） |

### 6.3 复现关键实验的最小命令

```powershell
# 跑一轮（自动重试，按输出行数判成功）
powershell -NoProfile -ExecutionPolicy Bypass -File `
  D:\MatePad11\HarmonyOS7-DBY-W09\work\run_lab2.ps1 -Phase samgr-permission-nop-connect -OutFile x.out
```

```sh
# 死循环旁证（把函数入口 b .）
python3 work/wsl_patch_loop.py 0x57a9bc work/h7-render-createnodesurface-loop.so
# 部署为 /data/local/tmp/h7-local-render-service.so 后跑一轮，观察客户端是否卡死(exit 124)
```

---

## 7. 一句话交接

**H7 的 RS 客户端链路已经打通到"服务端确实建层、客户端拿到 ProducerSurface"，但 RS 合成循环没有 vsync 节拍、
buffer 申请到不了我们的 VDI、提交后端又拿不到 DRM master / 厂商 HWC —— 这三件事全部指向
"实验室缺少 VSync 与 display buffer HDI 服务、以及 H7↔QTI HWC 桥接"，需要在放宽约束或补齐服务之间做选择。**