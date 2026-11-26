> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# DBY-W09 原生 H7 目标与执行状态

更新日期为 2026-11-22，北京时间。用户已选择“选项 1 补齐最小服务链，选项 2 承担实机上屏”，应用中的目标正文已保存并恢复为进行中。下文日期较早的记录作为历史证据。

## 当前目标

在华为 MatePad 11 DBY-W09 的物理面板上显示由真实 HarmonyOS 7 系统组件渲染的可交互系统界面，优先尝试 WKI-W10 平板供体的设置本地页，也可采用原生开机向导或桌面。至少一次实体手指触摸须改变该界面状态，保存同一轮的真机画面、H7 渲染和输入证据。允许显示性能和其他硬件适配暂不完整。

执行主线为“选项 1 补齐最小服务链，选项 2 承担实机上屏”。

第一阶段沿用 D:\MatePad11\HarmonyOS7-DBY-W09 的 WKI-W10 供体和现有隔离实验材料。优先复用供体 allocator/composer 的配置、driver、service、HDI/VDI，核对实际加载路径、服务注册、客户端取得对象、RequestBuffer 和分配返回。定位 RS 的 VSync 连接、调度和回调，推进真实 H7 缓冲区及连续帧。同时准备所选系统页的 foundation、appspawn、BMS/AMS/WMS 和输入依赖。必要的兼容实现以具体缺失接口及可复测结果为依据。

第二阶段以原厂 recovery 内核和现有 preinit/recovery 运行环境承载 H7 服务，复用 DBY 已验证的 1600×2560@60 双 plane DRM/KMS 后端，将 H7 实际输出缓冲区送到面板。把服务、缓冲区、显示提交、系统页启动和触控观测合并进少量受控启动实验，并执行既有恢复及哈希核验。现有内核对 H7 的缺失接口继续单独核实。

第三阶段沿 DBY 实体触屏 evdev、H7 输入和窗口派发验证页面变化，完成最终验收。允许软件 VSync、降低渲染分辨率或刷新率、CPU 合成和像素复制。Android SurfaceView 保留为遇到具体障碍后的备选，后续投入由实测结果决定。

减少设备重启次数，合并相关实验。BinderFS 沿用经当前设备状态核实的既有节点，遵守已有设备操作与恢复约束。研究事实以最新原始代码、日志和实机结果为准，分别记录已验证结论与待证假设。

## 2026-11-22 原版窗口/屏幕与 compositor 最新检查点

原版libsms MockSessionManagerService SA4606和ScreenSessionManager SA4607已同进程注册；真实Binder查询均非空。屏幕服务驱动RS首次进入真实CreateLayer/LAYER_BUFFER/PREPARE/CLIENT_BUFFER/提交入口。旧自有VDI误将HDI cacheCount下沉为zorder，CreateLayer四参数写坏输出指针导致SIGSEGV；现按原版服务实际调用修正为三参数，SetLayerBuffer修正为四参数，生成器和源码同步更新。

新no-panel软件VSync构建build-layer-abi-20261122，SHA bbd201b51af0ab678d7cacc37f32931bd7514f4895ed150b66e7f420d395b6af。带/不带ptrace的两轮均运行到预设65秒，各13次watchdog派发，2次1600×2560 format12 stride6400 size16384000 CLIENT_BUFFER，停于PANEL_COMMIT_DEFERRED。已消除此路径CreateLayer崩溃，未实际接管面板。

尚未启动真实Settings/向导/桌面、验证一般窗口会话或实体触摸。当前实际合成buffer内容也未读回，不能自动套用前轮GL诊断素材内容。下一阶段准备已整理原版AccessToken3503及BMS/AMS/AppMS等90库闭包和appspawn/aa，均尚未运行。

[本轮完整记录](../10-milestones/H7-WINDOW-SERVICES-COMPOSITOR-20261122.md)；首选run_window_direct_foreground.sh。目标完整保留并继续，最终仍由recovery上屏与H7实体触摸完成验收。

## 2026-11-22 原生 GL 像素最新检查点

真实H7 BootAnimation已解码4张诊断图片，原生RSSurfaceOhosGl/FrameOhosGl完成三次1600×2560 Draw/Flush；通过供体CoreCanvas::ReadPixels取回三张完整RGBA帧，每张16384000字节。逐字节核对符合原生缩放和居中，PNG无损保存，设备/主机hash一致。此前图片列表为空的直接原因是ReadImageFile在EOF仍执行max=count=0的memcpy_s并得到34；仅对该已核对调用位置跳过零字节操作，其余复制原样转发。

这是诊断素材由真实H7组件绘制的像素证据，尚非Settings/桌面、物理面板上屏或触摸交互。RS compositor仍没有CLIENT_BUFFER/COMMIT；允许CPU复制的路线已有明确读回来源，系统页的通用捕获点仍需验证。

发现供体libsms.z.so的原版MockSessionManagerService构造SA4606，并包含真实MakeAndRegisterAbility/Publish路径，尚未实机启动；应优先核对其与ScreenSessionManager4607/SceneBoard的生产调用顺序，继续推进原生系统页服务链。不要仅因旧profile写libwms.z.so就假定没有WMS实现。

[本轮完整记录](../10-milestones/H7-NATIVE-GL-PIXELS-20261122.md)；材料 `work/rs-frame-audit-20261122`。本轮无重启、刷写、面板接管，专用Binder权限已恢复，目标完整保留并继续。

## 2026-11-22 原版参数监听服务 / RS 存活最新检查点

已接入WKI-W10原版sa_main、param_watcher SA3901及原始profile。真实SAMgr查询3901取得服务对象，999999反例返回空。RS主循环相对首次watchdog入队由15.770秒缩短至3.735秒；NativeWindow及原生动画两轮各运行到预设65秒上限，均13次正常派发watchdog检查、零主动退出请求。此前约25秒的hicollie退出堵点已在该观察范围消除，未禁用watchdog。NativeWindow两帧提交仍成功。

原生动画能创建/绑定EGLContext，但没有composer缓冲或提交，Settings系统页、物理面板显示和手指交互仍未完成。新增原版图像插件及依赖已准备，尚无成功解码证据。后续从原生帧产生、事务和窗口树依赖继续，不再将缺少内部符号拦截日志当作事件未派发。

以真实CheckSystemAbility作为就绪判据；普通文件模拟/dev/kmsg会被不同进程交错覆盖，旧insert SA文本判据会出现假阴性。实验无重启/刷写，专用Binder 1e4:6恢复root:root0600，宿主samgr942/composer1194正常。

[本轮完整记录](../10-milestones/H7-PARAM-WATCHER-RS-LIVENESS-20261122.md)，材料 `work/rs-event-audit-20261122`。下方NativeWindow/EGL及更早检查点为历史。

## 2026-11-22 NativeWindow / EGL 最新检查点

真实 H7 NativeWindow 已连续两次完成1600×2560跨进程 Request/Map/Unmap/Flush，客户端退出0；原版 H7 EGL包装层补齐完整Mesa及libdrm依赖后初始化EGL1.5，RS多个EGLContext创建/绑定成功。正确软件VBlank约16.8–17.0ms；并修复旧ARM64 nanosleep号115→101。

当前仍未出现 RS compositor 客户缓冲与真实合成提交。RS被libhicollie watchdog的HandleWaitedFullState主动_exit(0)，所采渲染/合成线程处于事件等待，需核对超时任务、事件入队与唤醒。原生动画对照也未越过此阶段。当前正常系统构建明确禁止面板提交，最终系统页上屏与手指交互仍未完成。

[本轮完整研究记录及复测入口](../10-milestones/H7-NATIVEWINDOW-EGL-PROGRESS-20261122.md)。目标继续有效，仍执行选项1补齐服务链、选项2承担recovery上屏。

## 2026-11-22 本地分配与 RS 缓冲区新进展

补齐原版 WKI mapper 与 metadata，修复自有 buffer VDI 固定拒绝本地分配能力的问题。正式源码构建通过实机 OH_NativeBuffer 64×64、1600×2560 分配/释放及不支持请求拒绝矩阵，四项均通过。

在缺失远端 allocator 的隔离根中，使用限定子进程的显式本地策略后，原版 HDI 经原版 mapper 调用 DBY VDI；真实 RS ProducerSurface::RequestBuffer 返回0，SurfaceBuffer 与 fence 非空，客户端退出0，RS持续存活。未加策略的对照在远端发现阶段超时。映射、FlushBuffer、消费/VSync/渲染及系统页仍待验证，无界面上屏结论。

无重启/刷写/接管宿主显示，专用 Binder 节点已恢复权限。WSL 本身正常，沙箱外可用原 Ubuntu Clang21。

本轮[完整证据与复测入口](../10-milestones/H7-LOCAL-BUFFER-PASSTHROUGH-20261122.md)；实验目录 `work/buffer-chain-audit-20261122`。

## 本次继续的起点

2026-11-22 完整交接记录了 RS 会话、屏幕 ID、connect token、节点和 ProducerSurface 的进展。真实 H7 首帧、系统页启动和实体触摸闭环仍待完成。供体 allocator/composer 的配置与库已经存在，应从实际运行链核对缺失步骤。

当前 VDI 的源码与导出清单未包含交接中所称的 CreateVSyncConnection 返回 -5 桩。WKI 原版相关符号属于 RS 连接，应根据同一轮连接创建、返回值、调度与帧输出验证 VSync 假设。AllocMem 未命中用于定位调用尚未到达，后续继续区分服务发现、库加载、ABI、Binder 处理与底层分配结果。

现有 DBY KMS 后端已有双 plane 提交代码，历史 recovery 记录确认日志画面完整上屏。H7 实际输出缓冲区的格式、导入、同步和面板呈现仍待实测。恢复实验沿用已审查的启动与回退范围，按同轮日志核对阶段。

最新交接为 [完整报告](../20-reviews/H7-HANDOFF-FULL-20261122.md)，前序记录为 [三对话报告](../20-reviews/H7-THREE-CONVERSATION-RESEARCH-REPORT-20261121.md)。
## 调整前的实机路线

沿用原厂 DBY 4.19 内核和 WKI-W10 平板用户空间。先在 4.3 的隔离环境验证供体 SAMgr 发布、客户端取得真实 SA 10、RenderService 产生客户端合成缓冲区，再通过 DBY 双 plane KMS 交给物理面板。用 SA 3101 和窗口派发确认手指动作。在当前开机内合并实验；若确需原厂 recovery 对照，先审查镜像、回退和隐藏写入路径。旧 DS128 保留作对照，不直接复用其刷写和日志路径。详见 [独立技术审查](../20-reviews/H7-INDEPENDENT-TECHNICAL-REVIEW-20261115.md)。

## 2026-11-15 实机结果

- 双 plane 扫描接入 DBY VDI Commit。按内部 DSI、1600×2560@60、CRTC 能力、像素格式及属性找候选；先 TEST_ONLY，再同步提交同一个 FB 的左右两半。后续维持已验证的 plane 配对及格式。测试路径以全屏线性 32 位 RGB 缓冲区为前提，真实供体缓冲区的 modifier 和同步仍待首次提交验证。旧 CRTC 自检保留，新增的 --check-split 不获取 master、也不提交帧。
- 最终构建 composer SHA-256 为 c96522d454de66d6c95b67c1814b9e858aa8c36aabcc18a62386a1e5f2f51f84。构建及 ELF/导出检查通过。实机只读检查发现 60 Hz 的候选 plane，供体 composer 工厂加载最终库并收到 display=0 connected=1。正式 RenderService 跟踪使用前一构建 95a7b816…，证实加载新路径并到达 DRM 枚举，随后以信号 42 退出，尚无真实 Commit。两者用私有挂载加载。
- DS128 历史 root 运行方式与 donor UID/GID 5555 对照。使用同一供体参数集合和两个独立私有命名空间，SAMgr 在 root 对照返回 0，参数服务日志看到原生写入 bootevent.samgr.ready.true；在供体 UID 下返回 -14700103。证明参数服务器具备收取本地 SAMgr 真写入的能力，失败随运行身份切换。首次共享命名空间对照的第二项在初始化阶段退出，最终以独立命名空间复测为准。身份启动器与 Binder 节点也随实验配置变化，因此不把差异单独归因于 UID 或某项安全检查。这是对照结果，首选仍是让供体服务按正常身份完成注册。
- 下一次重点是核对供体身份下究竟命中哪份参数权限记录，包括标签解析和客户端实际库绑定，随后在同一会话核对 SA 10 和首帧。必要时启用经过复核的原厂 recovery 对照。不以临时就绪值、测试条或动画作为最终验收。
- 本轮未重启、刷写或接管正常显示。H7 首帧和触控均未达到验收。

证据 plane 枚举（本地材料：`outputs/reports/H7-SPLIT-PLANES-DEVICE-20261115.log`；公开包未收录） · 最终库热插拔（本地材料：`outputs/reports/H7-SPLIT-COMPOSER-HOTPLUG-20261115.log`；公开包未收录） · RenderService 跟踪（本地材料：`outputs/reports/H7-SPLIT-COMPOSER-RENDERSERVICE-20261115.log`；公开包未收录） · 参数对照（本地材料：`outputs/reports/H7-SAMGR-DS128-IDENTITY-COMPARE-20261115.log`；公开包未收录） · ABI 检查（本地材料：`work/graphics-vdi/prototype/build/abi-verify.txt`；公开包未收录）。

## 参数启动器修正

旧诊断入口的 ADR 从配置路径第 5 个字节开始读取，实际传给 LoadParamsFile 的是 tem/etc/param，既有“完整目录已加载”结论撤回。两个出错跳转也曾跳过栈恢复，现一并修正。生成器新增 --directory，可重建单文件及完整目录两种副本。实机完整目录复测后 DAC 共享表出现此前没有的 ready、ondemand、setprior 等键段，SAMgr 供体身份的返回由 -14700103 变成 -14700104。此码仍表示调用失败。

使用修正版参数服务与最终双 plane composer 联合运行，参数服务记录了对 bootevent.samgr.ready=true 的处理尝试，尚未证明成功写入；RenderService 仍在首帧之前退出，原生动画的 SA 10 查询仍走空对象分支。下一步区分服务端收到的请求与最终写入结果，特别是参数文件标签和调用身份。实机实验同一次开机完成，未刷写或接管显示。

证据 DAC 修正复测（本地材料：`outputs/reports/H7-SAMGR-DAC-PATH-FIX-20261115.log`；公开包未收录） · 联合复测（本地材料：`outputs/reports/H7-RENDER-FIXED-PARAM-20261115.log`；公开包未收录）。
## 参数区容量与显示模式初始化

实机确认隔离启动时供体 init 从 /etc/param/ohos.para.size 读取容量。只挂载 /system/etc/param 时，bootevent 区实际为 1024 字节，头部显示仅余 4 字节；文件中没有 SAMgr 的 true 值。将原始 WKI 参数目录在私有命名空间同时挂到 /etc/param 后，区大小恢复为供体配置的 2097152 字节。按 UID/GID 5555 启动的 SAMgr 写入返回 0，文件出现 bootevent.samgr.ready=true。随后 RenderService 也写出了自己的 true 值。

越过参数关后，初版 VDI 在 GetDisplaySupportedModes 的 _Znwm 调用处 SIGSEGV。VDI 构建现显式链接供体 libc++.so 且拒绝未解析的直接符号，ABI 检查通过。实机仅替换 composer VDI 验证，RenderService 持续运行至 35 秒超时，先前崩溃未复现；buffer 库同样已构建，尚未实机更换。动画 SA 10 查询仍落到空对象分支，并且无 CLR/KMS 帧提交。下一项验证是跟踪 SA 10 发布返回和对方读取的 Binder 对象。所有实验均在当前开机和隔离运行根内完成。

实机复测（本地材料：`outputs/reports/H7-PARAM-CXX-RENDER-DEVICE-20261115.log`；公开包未收录）

## SA 10 发布与 MMI 复测

- RenderService 的 AddSystemAbility(10, …) 已实机调用。返回断点 VA 0x5c3d00（文件偏移 0x5c2d00）观察到 w0=1。使用未加此断点的 RenderService，约 10 秒和 20 秒后用供体动画客户端分别查询，均命中 VA 0x138dc 的空对象分支。两项就绪参数都为 true，RenderService 持续运行至超时，说明就绪标记与 SA 10 成功发布是两个阶段。更早的一次延迟查询因启动时缺少 /animation-probe 库路径而返回 127，上述复测已补齐该路径。
- 参数修复后，用供体 input Unix 身份复测 SA 3101。sa_main 仍在打开真实配置和专用 Binder 后退出 0，记录未见输入库或 evdev 打开，尚未验证 SA 3101 成功。随后采集的原版日志显示 SAFWK 命名进程为 multimodalinput，SAMgr 在 CanRequest 记录 callingTkid=6696、tokenType=0。该轮未采到具体注册方法的返回码。旧脚本触控复测后留下专用 Binder 节点属主 6696，已恢复为 0:5555、0660，并修复清理逻辑，实机确认修订版运行前后属主和模式一致。
- 当前隔离根的 /dev/access_token_id 打开返回 ENOENT，宿主存在该节点。专用 Binder 的只读查询确认协议 8、功能掩码 0x1，支持基础 tokenid 功能，未宣告 sender-info 功能。同轮另以隔离根中的普通文件收集供体 SAMgr 原生日志，和 AddSystemAbility(10) 返回断点配对。SAMgr 写入 ready 成功，随后在 CanRequest 收到 callingTkid=0、tokenType=-1，并记录 AddSystemAbilityInner PERMISSION DENIED。该证据定位到供体服务认证。历史 DS128 在 donor init 启动下也记录 AccessToken 的部分内核操作失败及多个 AddSystemAbility 拒绝，那组拒绝时间早于同轮 RenderService 条目，无法确认它们对应 SA 10。
- 优先找出供体正常启动条件缺失在哪一步，先核对 donor init 服务配置、实际调用错误与 DBY 已支持的 Binder/AccessToken 接口。下一项是区分 donor init 没有按服务配置建立身份，以及 DBY 内核未完整承载 H7 原生服务令牌两类条件。DS128 对照提示重复运行旧镜像的信息增量低。原厂 recovery 批量验证需先准备能记录服务启动及认证请求的候选，并核对回退路径。如果确认 DBY 的特定内核 ABI 阻断 SA 发布，按该接口评估受支持的实现与启动途径。图形侧接着验证真实 H7 客户端至少两个不同缓冲区、DBY 60 Hz 双 plane Commit 与面板输出，并验证 SA 3101 到 H7 窗口的触摸派发。设备本轮保持原 4.3 启动，未刷写、未重启、未接管显示。

本轮实机证据（本地材料：`outputs/reports/H7-SA10-REGISTRATION-DEVICE-20261115.log`；公开包未收录） · 历史 DS128 日志（本地材料：`outputs/graphics-line-ds128/h7-kmsg-ds.txt:6731`；公开包未收录） · [公开 SAMgr 服务端参考](https://github.com/openharmony/systemabilitymgr_samgr/blob/master/services/samgr/native/source/system_ability_manager_stub.cpp)

## DBY 原厂内核上的显示缓冲实测

- 在 H7 musl 与 Mesa/KGSL 隔离根中，让 DBY buffer VDI 分配线性 RGBA 缓冲。导出时补上 O_RDWR 后，KGSL mmap 的 Permission denied 消失。64×64 和 1600×2560 均能在独立 DRM 文件描述符完成 PRIME 导入、ADDFB2 注册和 RMFB 释放。该项实验没有取得面板控制权。
- 修正导出标志后，全帧 CPU 映射和 GPU glReadPixels 仍偶发像素不一致，主要集中在新缓冲的第一帧。在首次 EGL 导入前用标准 DMA_BUF_IOCTL_SYNC 的 WRITE 区间对整个缓冲清零，对照验证两种尺寸及相继两帧全像素一致。单独开启 Mesa sysmem 仍会复现错像素。
- 同步初始化已加入 buffer VDI 的正常分配路径，并在映射或同步出错时释放 fd 和 GEM 句柄。修订后的 VDI 在默认 Mesa 配置连续通过五轮。每轮两种尺寸各测两帧，GPU 和 CPU 读回逐像素对比均为零差异，且 DRM 帧缓冲注册与释放均返回 0。构建和 ABI 校验通过。buffer VDI SHA-256 为 698bc6ea13a5bd641b5108984e8d86d383ea76135f0a1d77bc6335df099b9e1e。该修复只在本机验证了线性 RGBA 路径，根因尚未定位到内核函数。
- SA 10 仍是原生界面链路的首个已确认阻塞点。图形侧的下一项是通过 WKI 原生 allocator HDI 与 Surface 跑真实调用，再把该缓冲交给 DBY 的双 plane 提交。触摸需继续跟踪 SA 3101 和窗口派发。本轮保留原 4.3 面板控制，未重启、未刷写。离屏纯色仅用于逐像素校验。

设备原始摘录（本地材料：`outputs/reports/H7-DBY-VDI-GPU-BUFFER-DEVICE-20261115.log`；公开包未收录） · [缓冲实现](../../../work/graphics-vdi/prototype/src/buffer_vdi_dby.cpp) · [离屏探针](../../../work/graphics-vdi/prototype/selftest/buffer_gpu_probe.cpp) · [Linux DMA-BUF 同步接口](https://docs.kernel.org/driver-api/dma-buf.html#dma-buffer-ioctls)

原生 allocator 复测已通过。独立进程加载 WKI 原版 liballocator_service_1.0.z.so，以其原版 AllocMem 创建和释放 NativeBuffer。供体 allocator 通过正常工厂加载 DBY VDI，两种尺寸各渲染两帧，连续三轮 GPU 与 CPU 零像素差异，DRM 导入、注册、删除均成功。该实验确认本地供体 allocator 到 DBY VDI 的 ABI 和资源交接。尚未走 HDF 远端 allocator、实际 Surface 生产者或 KMS atomic 提交。优先解开供体 SA 10 发布后，再连原生 Surface 与已通过的缓冲路径。

原生 allocator 实测（本地材料：`outputs/reports/H7-DONOR-ALLOCATOR-DEVICE-20261115.log`；公开包未收录） · [实验运行脚本](../../../work/graphics-vdi/prototype/selftest/run_buffer_gpu_device.sh)

## 原生 NativeBuffer 与 HDF 管理器

- 使用 WKI 原版 libsurface.z.so 的 OH_NativeBuffer_Alloc 请求 64×64 RGBA，成功进入供体 API 并打开专用 Binder，返回空对象。供体 libhdi.z.so 在 IServiceManager::Get 中向 SAMgr 查询 SA 5100。观察断点在查询结果为空的原始分支 VA 0x1080c（文件偏移 0xf80c）命中，证明失败发生在找到 HDF 管理器之前。
- 在同一实验环境额外启动 WKI 原版 hdf_devmgr，使用供体配置中 UID/GID 3044 与组 3009、3066、1065。供体二进制在 VA 0x12404 调用 HdfRemoteServiceRegister，参数为 SA 5100。本轮服务打开专用 Binder，SAMgr 多次记录调用方 token 值 3044、类型 0，并拒绝 AddSystemAbility。hdf_devmgr 退出 1，NativeBuffer 复测超时。另一轮断点在 VA 0x12408 记录 HdfRemoteServiceRegister(5100) 返回 1，同轮 SAMgr 原生日志再次记录拒绝。该轮只复现 Unix 身份。正常启动所需的原生 AccessToken 仍待验证。此前 recovery 也曾观察到 /dev/dev_mgr 和 /dev/hdf_kevent 缺失，是否构成独立阻塞需在服务发布之后核对。
- 实机再次核对 recovery、recovery_ramdisk、boot、ramdisk、dtbo 的完整长度和 SHA-256，五项均与本地已使用的基线镜像相符。旧 runner 和 DS128 各有主动写 misc 的路径，现有证据支持先设计可验证的单轮启动对照，保持原有授权范围。对照应配对记录 SA 10、5100 和输入进程的正常 init 启动与注册结果。当前未刷写、未重启、未接管面板。

实机证据（本地材料：`outputs/reports/H7-NATIVEBUFFER-HDF-DEVICE-20261115.log`；公开包未收录） · [探针](../../../work/graphics-vdi/prototype/selftest/native_buffer_probe.cpp) · [复测脚本](../../../work/graphics-vdi/prototype/selftest/run_native_buffer_device.sh)

## 回退核验与 recovery 对照条件

- 从已验证的 boot 与 recovery 镜像分别提取压缩内核和内置 Kconfig。两份内核不同，Kconfig 仅有三个选项差异，均为华为维护、SysRq 复位或完整转储。Binder、BinderFS、AccessToken 配置相同。真机当前 /proc/config.gz 解压摘要与 boot 镜像内置配置一致。两份内核都包含 AccessToken 驱动的命令错误字符串。配置和字符串不能证明运行时 ABI 完全一致。
- DS128 的 preinit 在供体 init 之外按定时顺序启动 samgr、hdf_devmgr、两个 HDF host 和 render_service，并把 /chipset、/vendor、/chip_prod、/sys_prod 下的 init 目录临时遮蔽。该轮日志中 donor init 处理晚到的 start samgr 请求时已经将服务标为 invalid；同轮还记录 /system/bin/param 的路径检查失败。历史拒绝缺少 donor init 正常启动目标进程后的配对证据。日志确认供体 init 尝试建立系统级原生权限表，DBY recovery 内核拒绝其中部分请求。现有日志没有按目标服务记录登记、进程获得身份、Binder 传递与服务端验证这四段的结果。
- 新的只读核验脚本已对实机五个分区逐项校验长度与 SHA-256，并验证候选文件的错误长度和摘要会在连接设备前被拒绝。历史 DS128 文件只用来做摘要正例。新的 recovery 候选需要独立审计，其中目标服务应由供体 init 按原始配置启动，并在同一轮记录 SA 10、SA 5100 与输入服务的结果。当前优先在隔离环境收集原生服务启动的对照证据，减少信息重复的重启。本轮未刷写或重启。

内核配置对照（本地材料：`outputs/reports/H7-STOCK-KERNEL-CONFIG-COMPARE-20261115.log`；公开包未收录） · [只读核验脚本](../../../work/flash-session/verify_recovery_baseline.ps1) · [原生 init 的服务身份初始化参考](https://github.com/openharmony/startup_init/blob/master/services/init/standard/init_service.c)

### 设备端供体根路径核验

WKI system、vendor、chip_prod、sys_prod 的设备暂存件与本地 W10 base 四份镜像分别进行了整文件 SHA-256 对照，四项相符。使用只读 loop 在私有挂载命名空间挂载原版 system EROFS。原始 init、SAMgr、HDF 管理器、RenderService、sa_main 和 param 文件均可读取，init 哈希与本地已分析副本一致。镜像根中的 bin、lib 和 etc 是指向供体 /system 子树的绝对符号链接。挂载点外直接展开 bin/init 会读到当前宿主 init，沿供体根解析后得到原版 H7 /system/bin/init。这项验证把 DS128 的路径失败范围收窄到早期启动进程看到的根目录或挂载时序，仍需现场记录 PID 1 视角。只读 loop 已释放。

供体根路径的实机证据（本地材料：`outputs/reports/H7-WKI-ROOT-VIEW-DEVICE-20261115.log`；公开包未收录）

### 供体 libc 与隔离 PID 1 复测

将原版 WKI system 以只读 EROFS 加 tmpfs 上层的方式挂载。探针通过供体解释器启动，实机确认自身是隔离命名空间的 PID 1。分别以 root 和 SAMgr Unix 身份，对 9 个关键路径执行原始 newfstatat、供体 libc stat 和只读 open。两组启动共 36 条全通过，覆盖 /bin/init、解释器、SAMgr、HDF 管理器、RenderService、sa_main 及 AccessToken 配置。简单的 overlay/chroot 或 PID 1 条件没有复现历史路径故障。探针未执行 init 的重挂载、配置或真实服务启动阶段，历史失败仍需在这些阶段取证。

随后在同一隔离根比较占位文件与真实 /dev/access_token_id。只读 GET 请求对文件返回 -ENOTTY，对真实设备返回 0。该进程的服务令牌仍为空，说明当前内核能响应这条基础查询，且仅将设备放进隔离根并不能让普通进程拥有供体服务身份。下一步需要观察原版 init 按服务配置初始化身份后的结果。两个试验均在同一开机内完成，未刷写、切换显示或触摸。

本轮实机日志（本地材料：`outputs/reports/H7-WKI-LIBC-PATH-DEVICE-20261115.log`；公开包未收录） · [诊断程序](../../../work/wki_root_path_probe.cpp) · [复现脚本](../../../work/run_wki_root_path_probe.sh)

补查 DS131 历史 cache，保留的辅助进程在 chroot(/proc/1/root) 之后也能对 SAMgr 与 param 执行原始 stat。该日志时间戳和 DS131 收集清单一致，与 DS128 的首次失败日志属于不同轮次。它只证明采样时文件可达。下一轮应在真正的 init 内记录早期重挂载分支，以及第一次 ServiceStart 对实际 argv[0] 调用 stat 的返回值和 errno，避免再次靠事后探针推断。

历史快照时间对照（本地材料：`outputs/flash-readiness/test-ds131.log:74`；公开包未收录）

### 原版二阶段 init 入口实测

使用已校验的 WKI init 诊断副本作为嵌套 PID 命名空间的 PID 1，搭配只读 EROFS 与 tmpfs overlay。诊断副本在 VA 0x64d34 仅放置停止断点，执行到此即结束子进程。平板实测先触发供体自身的 SHA-512 指令能力探测，VA 0x3b690 的 sha512su0 产生 SIGILL。最早一版跟踪器在该信号处误停。转交原有处理函数后，原版逻辑正常前进到断点。已用本轮映射反算核实两处虚拟地址。

断点位于 IsOverlayEnable 返回与 SystemInit 之间。寄存器显示本轮走二阶段入口，供体自身判定无需重挂载。该结论适用于当前开机下的这组挂载。隔离进程在启动系统配置前退出，尚未观察首次 ServiceStart 或原生服务身份。供体完整 init 配置包含全局 sysctl、硬件设备和服务授权操作，下一轮需要使用隔离系统环境或审查过的 recovery 对照来取得这些记录。首次路径检查应记录 VA 0x5d380 的原始 argv[0] 与 VA 0x5d384 的 stat 返回值。本轮未刷写、重启或切换显示。

实机入口日志（本地材料：`outputs/reports/H7-WKI-INIT-ENTRY-DEVICE-20261115.log`；公开包未收录） · [诊断副本生成](../../../work/stage_wki_init_entry_copy.ps1) · [隔离运行脚本](../../../work/run_wki_init_entry_trace.sh)

## 原厂内核权限表 ABI 与实机 VBlank

- 对已核验的 boot 和 recovery 镜像解压内核，沿 access_tokenid_ioctl 诊断字符串定位实际分派函数。两份均只分派类型 A 的 1–4，5 和 16 会走 EINVAL。原版 WKI init 的原始指令在 VA 0x4d618 对 /dev/access_token_id 发出权限表请求 0x41044105。DS128 和 DS131 的原厂 recovery 日志同样记录 init 的 5 和 16 被拒绝。基本 GET 成功与权限表不可用可同时成立。该差异足以否定原厂 recovery 能补齐权限表的假设，但还不能单独解释 SA 10、SA 5100 或 SA 3101 各自的完整失败链。
- DBY VDI 新增 VBlank 诊断入口。Dozing 时内部 CRTC inactive，等待返回 EINVAL。短暂唤醒并确认内部 CRTC active 后，在原系统 composer 服务继续持有 DRM master 的情况下，两轮取得共 8 个真实 VBlank。各轮帧间隔为 8.324–8.347 ms，约 120 Hz，区别于探针枚举的 60 Hz 候选模式。运行后恢复 Dozing。探针未接管显示，真实 VBlank 尚未接到 H7 composer 回调。当前 Commit 驱动回调仍可能让首帧等待首个 VSync。
- 本轮未重启或刷写平板。主机 QEMU 10.2.1 已从 Ubuntu 源解包到 D 盘项目内，virt ARM64 机器类型可用。当前真机尚无 H7 页面验收。

原厂 ABI（本地材料：`outputs/reports/H7-ACCESS-TOKEN-STOCK-ABI-20261115.log`；公开包未收录） · 供体 init ABI（本地材料：`outputs/reports/H7-WKI-INIT-ACCESS-TOKEN-ABI-20261115.log`；公开包未收录） · VBlank 实测（本地材料：`outputs/reports/H7-DBY-VBLANK-DEVICE-20261115.log`；公开包未收录） · 实机虚拟化配置（本地材料：`outputs/reports/H7-GUEST-CAPABILITY-DEVICE-20261115.log`；公开包未收录） · 主机 QEMU（本地材料：`outputs/reports/H7-GUEST-QEMU-SETUP-20261115.log`；公开包未收录） · [OpenHarmony QEMU 对照](https://github.com/harmony-contrib/ohos-qemu/releases/tag/v20261107)

## 主机 AArch64 系统对照与 WKI 首个页面

- Debian ARM64 对照已在主机 QEMU 启动至 PID 1，之后正常关机。已验证的 OpenHarmony 7 ARM64 2-in-1 发布包两次进入自身原生 init、SAMgr 和服务发布，第二次在约 62 秒插入 SA 5100。在约 106 秒采集到 800×500 黑屏，当前串口未确认 SA 10 与 SA 3101。虚拟机全程只用快照磁盘，第二次的虚拟网卡限制在访客网络，无端口转发。
- OpenHarmony 对照内核为 6.6.101，启用 Binder sender-info 和 AccessToken，未启用 EROFS。对照启动仍拒绝 0xc0084110，但 SA 5100 随后正常发布。这个反例仅适用于 OpenHarmony 对照，说明不能把某条权限 ioctl 拒绝直接等同于所有服务发布失败。WKI 四份原始文件系统需要 EROFS。下一步在隔离 guest 准备支持 EROFS 的同源内核，挂载四份原始供体镜像并记录 H7 init、SAMgr 与服务发布，保留 OpenHarmony 自身系统镜像作为同机对照。
- 已从 WKI 原始 system 镜像提取并校验 Settings 与开机向导 HAP。Settings 的应用为 com.huawei.hmos.settings，主 Ability 为 com.huawei.hmos.settings.MainAbility，清单支持 tablet 并导出主 Ability。华为开机向导同样支持 tablet，元数据中主 Ability 未导出。首个交互验收选用 Settings 主 Ability，在真实 Bundle/Ability 服务可用后进入本地页面。

主机启动烟测（本地材料：`outputs/reports/H7-GUEST-ARM64-BOOT-20261115.log`；公开包未收录） · 对照启动摘要（本地材料：`outputs/reports/H7-GUEST-OHOS-CONTROL-BOOT2-20261115.log`；公开包未收录） · 对照完整串口（本地材料：`work/h7-guest/ohos-control/control.serial.log`；公开包未收录） · 内核配置（本地材料：`outputs/reports/H7-GUEST-OHOS-CONTROL-CONFIG-20261115.log`；公开包未收录） · WKI 原始 HAP（本地材料：`outputs/reports/H7-WKI-NATIVE-SYSTEM-APPS-20261115.log`；公开包未收录）

## WKI 原版 PID 1 完整系统对照

Debian ARM64 全系统对照已从只读 virtio 磁盘挂载 WKI 原版 system、vendor、sys_prod 和 chip_prod 四份 EROFS。guest 启动前导在执行前核对 /system/bin/init 的完整 SHA-256。随后原版二阶段 init 以 PID 1 读取配置、初始化参数并执行真实 pre-init，进入 load_access_token_id。串口分别出现 TrySpmAddEntries 与 TryAddPermissionToKernel 返回 -2。在 Debian guest，/dev/access_token_id 缺失。原厂 DBY 是节点存在而扩展请求被拒，二者是可区分的对照。测试数据在 guest tmpfs，四份原图保持只读。

独立内核验证继续分两轴。当前 OpenHarmony 发布内核具备 AccessToken 和 Binder sender-info，缺少 EROFS，负对照准确在挂载 system 返回 ENODEV。为保留厂商原版 init 与策略数据，正用同一台主机生成 ext4 文件系统对照副本，核对每个文件的内容、属主、模式、链接及可读的扩展属性，再在发布内核上用快照启动。原始文件系统路线的同源 6.6.101 配置已启用 EROFS、overlay、Binder sender-info 和 AccessToken。固定内核源码已下载，当前完整重建停在未提供的 XPM 类型头。三个 common_modules 目录按发布清单已复原 56/56 个文件，下一步继续核对生成输入和板级构建步骤。两条路线都留在电脑上验证，平板本轮零重启、零刷写。

延长到 166 秒的 Debian guest 日志显示 WKI init 完成权限表尝试并执行了后续多项硬件初始化，末尾仍有 PID 1 watchdog 日志。本轮没有 SAMgr 成功注册的记录。独立观察在约 13 秒和 39 秒看到 PID 1 的 /data 持续挂载为读写 tmpfs、/dev/binder 存在、/dev/access_token_id 缺失。约 72 秒的 bootfail 另记录无法创建 /data/.ro_test，需结合之后的 PID 1 视图解释。system 的 ext4 对照镜像已通过 12,885 项逐文件验证。Linux 普通复制曾改变 vendor 部分软链接的元数据，未启用那份副本。vendor、sys_prod 和 chip_prod 正使用已验证的镜像生成方法。

加长启动（本地材料：`work/h7-guest/wki-debian-extended.serial.log`；公开包未收录） · PID 1 观察（本地材料：`work/h7-guest/wki-debian-observer.serial.log`；公开包未收录） · system 对照校验（本地材料：`outputs/reports/H7-WKI-EXT4-GUEST-CONTROL-20261115.log`；公开包未收录）

WKI 启动脚本（本地材料：`work/h7-guest/run_wki_guest.sh`；公开包未收录） · Debian guest 串口（本地材料：`work/h7-guest/wki-debian-full.serial.log`；公开包未收录） · 无 EROFS 的负对照（本地材料：`work/h7-guest/wki-prebuilt.serial.log`；公开包未收录） · 内核编译日志（本地材料：`work/h7-guest/kernel66-build/build.log`；公开包未收录） · WSL 只读 EROFS 标签（本地材料：`outputs/reports/H7-WKI-EROFS-HOST-20261115.log`；公开包未收录）

### 根目录切换与首次 SAMgr 启动证据

旧启动入口用 chroot 交接。观察器确认 WKI PID 1 在 39 秒仍看到 overlay 根和可写 /data。75 秒、110 秒时根已回到只读 initramfs，/data 和三份供体挂载同时消失。这一结果解释了该轮后续的 /data 路径错误，也提供了历史 DS128 早期路径失败的一项可测试假设。

改用 initramfs 标准 switch_root 并移动 /proc、/sys、/dev 后，同样的原版 init 前进到 SAMgr 启动阶段。约 59 秒 WKI bootfail 报告 samgr 子进程故障并触发了 guest 自己的崩溃路径。Debian 仍缺少 /dev/access_token_id，同轮也有 getpeercon 返回 Protocol not available。日志尚未证明 SAMgr 成功 exec 或服务可被客户端取得。对照已证实启动根交接影响最早故障点。在具备 AccessToken 和 Binder sender-info 的 6.6.101 对照上继续记录同一启动阶段。

旧 chroot 串口（本地材料：`work/h7-guest/wki-debian-observer.serial.log:424`；公开包未收录） · switch_root 串口（本地材料：`work/h7-guest/wki-debian-switch-root.serial.log:417`；公开包未收录） · 6.6 对照启动日志（本地材料：`outputs/reports/H7-WKI-GUEST-66-EXT4-BOOT-20261115.log`；公开包未收录）

### 6.6.101 上的 WKI 服务与原厂策略

system、vendor、chip_prod、sys_prod 的 ext4 副本分别通过 12,885、5,228、40,252、10,983 项逐文件校验。校验内容覆盖文件内容、属主、模式、软链接及宿主可见 xattr，副本仅用于主机 QEMU 对照。WKI 原版 init 和系统文件来自同一 WKI-W10 镜像。应用侧仍优先 WKI Settings。

第一轮使用 6.6.101 和 ext4 镜像通过 switch_root。WKI SAMgr 进入 main 和服务管理器初始化，随后写入 ready 失败，原生 appspawn 故障触发 guest 崩溃。该轮 bootstrap 未准备首阶段的 selinuxfs，WKI init 的 security_getenforce 失败，因此这组服务进展属于启动对照。之后补齐首阶段 selinuxfs 挂载，内核 audit 证实原版 WKI policy.31 加载且进入 enforcing。原样移动 devtmpfs 会使 /dev 根、null 与 kmsg 标签与供体预期不符。参考 OpenHarmony 正常首阶段改用独立 tmpfs /dev 并只复制真实 guest 节点后，原生 init 进一步到达 AccessToken。/data 为 tmpfs 时，内核连续拒绝 AccessToken 数据锁文件的 SELinux 文件系统关联和加锁。已另启空白可标记 ext4 /data 对照，保持 WKI 原始策略，由 init 自行建立目录和身份文件。

镜像校验（本地材料：`outputs/reports/H7-WKI-EXT4-GUEST-OTHERS-20261115.log`；公开包未收录） · 6.6 初次对照（本地材料：`work/h7-guest/wki-66-ext4.serial.log:906`；公开包未收录） · 原版策略加载（本地材料：`work/h7-guest/wki-66-selinuxfs.serial.log:95`；公开包未收录） · 文件锁对照（本地材料：`work/h7-guest/wki-66-dev-tmpfs.serial.log:258`；公开包未收录） · 空白 ext4 /data（本地材料：`work/h7-guest/wki-66-data-ext4.serial.log`；公开包未收录） · [OpenHarmony 首阶段设备文件系统参考](https://github.com/openharmony/startup_init/blob/master/services/init/standard/device.c)

### enforcing 下的 HDF 和输入服务发布

使用同批已预检的 WKI 文件、标准 switch_root、selinuxfs、tmpfs /dev 和空白可标记 ext4 /data。内核确认原版 WKI 策略加载并启用 enforcing。此前 tmpfs /data 下的 nativetoken.json.lock 的 associate 和 lock 拒绝在本轮完整观察中未出现。原版 SAMgr 在 76 秒进入 main，80 秒记录插入 HDF 管理器 SA 5100，132 秒插入输入框架 SA 3101。两项均由 WKI 正常服务启动流程注册。约 110 秒的 SAMgr 就绪参数写入仍报告失败，未见 SA 10 注册和真实客户端帧。

下一轮已进入 QMP 并采集长窗口的 WKI 串口，计划检查原始 RenderService 启动、SA 10 与虚拟面板输出。为减少诊断影响，该轮不运行额外的 PID 1 观察器，继续保留原生 SELinux 策略和快照磁盘。其结果只定位 WKI 用户空间，DBY 真机渲染和手指交互仍是最终验收。

原版策略加载证据（本地材料：`work/h7-guest/wki-66-data-ext4.serial.log:99`；公开包未收录） · HDF 管理器（本地材料：`work/h7-guest/wki-66-data-ext4.serial.log:973`；公开包未收录） · 输入 SA（本地材料：`work/h7-guest/wki-66-data-ext4.serial.log:1254`；公开包未收录） · 当前采集日志（本地材料：`work/h7-guest/wki-boot/wki-frame.serial.log`；公开包未收录）

### RenderService、appspawn 和输入服务的共同 SIGILL

Cortex-A57 长窗口内，原版 init 对 RenderService 至少启动两次，未记录 SA 10 发布。SA 3101 发布后又注销。guest 最终沿 appspawn 故障路径崩溃。QMP 保留了终止现场，1280×800 的虚拟帧全黑。使用独立 userdata 副本保留了本轮 WKI 7.0.0.109(SP6) 的原生 faultlog 和 hilog。

两次 RenderService（PID 981、1150）、输入服务（PID 334）及 appspawn（PID 189）均在同一原版 libddgr.z.so 构造阶段崩溃。Build ID 为 47d074ac9a06c1b27b4060f860f9d803，ELF 偏移为 0x21a7b8，机器字 f8290108 对应 LDADD。输入进程的调用栈来自加载光标绘制组件，已越过 SA 3101 注册。最小指令对照在 Cortex-A57 收到 SIGILL，在 Cortex-A76 正确更新内存并返回 0。DBY-W09 真机 /proc/cpuinfo 报告 atomics。已用 Cortex-A76 启动同配置复测，保持 WKI 原始二进制、策略、文件系统和设备配置。

同轮串口（本地材料：`work/h7-guest/wki-boot/evidence-8826r3as/wki-frame.serial.log:1510`；公开包未收录） · 原生 RenderService 崩溃（本地材料：`work/h7-guest/wki-boot/evidence-8826r3as/userdata-logs/faultlog/temp/cppcrash-981-1794708126787.json`；公开包未收录） · 反汇编（本地材料：`outputs/reports/H7-WKI-DDGR-CPU-FAULT-20261115.log`；公开包未收录） · 指令对照（本地材料：`outputs/reports/H7-LDADD-CPU-CONTROL-20261115.log`；公开包未收录） · 真机 CPU（本地材料：`outputs/reports/H7-DBY-CPU-FEATURES-20261115.log`；公开包未收录） · [Arm LSE 指令](https://learn.arm.com/learning-paths/servers-and-cloud-computing/lse/intro/)

### Cortex-A76 对照首次发布原版 RenderService

保持同一 QEMU 内核、原版 WKI 镜像、设备配置和 enforcing，只把 CPU 从 Cortex-A57 调到 Cortex-A76 并用新的空白 userdata。guest 运行到采集时限，原生 appspawn 发出自己的 started 标记。HDF 管理器于 73.94 秒注册 SA 5100，输入服务于 126.59 秒注册 SA 3101，197.18 秒注销。原版 RenderService 的第二个进程于 248.01 秒注册 SA 10，约 6.6 秒后正常退出（exit 0），对应 SA 对象被移除。三次 RenderService 此轮均以 0 退出。尚无 SA 10 客户端实际使用或稳定注册的证明。1280×800 的末帧仅左侧 16 个灰色像素，未出现 UI。已将 WKI guest 默认 CPU 改为 Cortex-A76，A57 可用环境变量重跑。

QMP 中止后的 userdata 原件未改写，在副本回放 ext4 journal 后提取原生记录。日志盘含压缩厂商 HiLog 数据，提取到 RSScreenManager、RSMainThread 和 composer_host 标签，尚未从这些标签确定退出原因。后续优先取得 RenderService 的屏幕发现、composer/allocator 初始化、首帧和正常退出路径的配对日志。虚拟后端可先比较 WKI 自带 Mesa 25.0.1 和现有 OpenHarmony VirtIO composer。物理板仍使用 DBY 显示后端，保持最终首帧和实体触摸验收。

A76 串口原件（本地材料：`work/h7-guest/wki-boot/evidence-nm6ch6sw/wki-frame.serial.log:2036`；公开包未收录） · A76 首帧与服务摘要（本地材料：`outputs/reports/H7-WKI-GUEST-A76-NATIVE-RESULT-20261115.log`；公开包未收录） · 原始数据盘校验（本地材料：`outputs/reports/H7-WKI-GUEST-A76-USERDATA-REPLAY-20261115.log`；公开包未收录） · WKI 原版 Mesa（本地材料：`outputs/reports/H7-WKI-MESA-REFERENCE-20261115.log`；公开包未收录）

### 原版 RenderService 指令采集与首阶段启动对照

主机 QEMU 复现了 WKI 原版策略 enforcing、HDF 和输入服务发布。SA 10 在 guest 244.03 秒发布、244.90 秒移除。该轮最终 1280×800 虚拟帧只有左侧 16 个灰色像素。12 字节指令匹配命中了原版主线程和屏幕管理初始化，但 HdiBackend 热插拔签名过短，有多个重复地址。该轮热插拔命中不作为成功证据。新版探针将每个匹配窗口增加到 48 字节，按原版 ELF 的可执行段生成 25 个探测点，覆盖主程序初始化分支、HDI 屏幕发现、SAMgr 调用和退出。新版采集器在 SA 10 发布后抓取一张虚拟帧，同时保留末帧。首次运行遇到 DrvFS 并发读写短暂 ENODATA，已修复重试。 第一轮串口（本地材料：`work/h7-guest/wki-boot/evidence-c0uj5jrn/wki-frame.serial.log:1863`；公开包未收录） · 探针源码（本地材料：`work/h7-guest/wki-boot/graphics-reference/wki-render-probe.c`；公开包未收录） · [QEMU TCG 插件接口](https://www.qemu.org/docs/master/devel/tcg-plugins.html)

从 WKI-W10 原版 ramdisk 的 0x800 偏移提取 gzip cpio 并校验。其 /init 指向 bin/init_early，ramdisk 本身的 /usr 与 /system 是空目录。WKI fstab 原件声明 system 挂到 /usr，与 OpenHarmony 在该挂载后切换根的参考流程相符。现有供体对照直接进入第二阶段，PID 1 报硬件配置名缺失，foundation 也报 system sandbox 尚未建立。两组记录形成独立的应用启动缺口。原版首阶段短对照保留 fstab 的 hvb 标志，使用只读原版 system 镜像。虚拟机识别到 /dev/vda，WKI ueventd 未识别分区名，随后原版 init 报缺少 fstab.required，exec /bin/init 返回 ENOENT。下一步先核对正常启动所需的分区命名及 fstab 来源。首阶段测试未到达 EROFS 挂载和校验阶段。 WKI fstab 原件（本地材料：`work/lead-analysis/kernel-gap/data/h7-fstab.KirinT93B:4`；公开包未收录） · 原版首阶段串口（本地材料：`work/h7-guest/wki-boot/graphics-reference/wki-stock-firststage.serial.log:59`；公开包未收录） · OpenHarmony 根切换（本地材料：`work/openharmony-init-reference/interfaces/innerkits/fs_manager/fstab_mount.c:754`；公开包未收录）
48 字节探针复跑已结束。原版 RenderService 的同一库装载基址上依次命中 CoreComponentsInit、RSMainThread::Init、RSScreenManager::Init 和 HdiBackend::RegScreenHotplug。采集未见 HdiBackend::InitDevice、OnScreenHotplug 或 CreateHdiOutput 的命中。另一库装载基址下，探针记录 AddSystemAbility(10) 的调用和返回，其间 SAMgr 在 guest 320.34 秒记录发布，320.95 秒移除。当前匹配以指令和 ELF 偏移为依据，各库装载基址下的记录不能直接拼成同一进程的完整调用栈。停机前未命中当前探针所列的主程序返回和三个显式 exit(-1) 位置，SA 注销原因仍待追踪。guest PID 1 随后在 334.83 秒触发 SysRq 崩溃。

由 SA 10 发布日志触发的截图与末帧 SHA-256 相同，均只有 16 个灰色像素。由于日志采集每秒检查一次且本轮 SA 存活约 0.62 秒，触发帧可能晚于移除。下一个图形观测点是 RegScreenHotplug 进入 libcomposer 的 HdiDevice::GetInstance，再到原版 HDI 的 IDisplayComposerInterface::Get 和回调注册。应用线继续核对原版首阶段的分区发现和 foundation 的 sandbox 创建。两条线均留在主机对照，DBY 真机本轮零重启、零刷写。 48 字节采集摘要（本地材料：`outputs/reports/H7-WKI-A76-EXECUTION-PROBE-20261115.log`；公开包未收录） · HDI 入口反汇编（本地材料：`outputs/reports/H7-WKI-HDI-DISPATCH-20261115.log`；公开包未收录） · 同轮串口（本地材料：`work/h7-guest/wki-boot/evidence-2b68xtgs/wki-frame.serial.log:2635`；公开包未收录）
### 已到达原版 HDI composer 获取和回调调用

本轮把只读 QEMU 探针扩大到 32 个位置。新增的 libcomposer 和 HDI 实现均与 WKI system ext4 副本中的文件逐个核验 SHA-256 一致。原版 RenderService 在同一库装载基址依次进入 RSScreenManager::Init、HdiBackend::RegScreenHotplug、HdiDevice::GetInstance、IDisplayComposerInterface::Get，随后 Device 获取返回并执行回调注册的间接调用。之后进入 AddSystemAbility(10) 和 EventRunner::Run。guest 218.31 秒注册 SA 10，223.09 秒移除，原版 init 记录 PID 949 于 226.80 秒 exit 0。注册触发的帧与前轮灰点帧哈希相同。

后续应直接观测 0x6f6960 的回调注册返回分支、0x6f69f0 的失败分支和 HDI proxy 的注册入口，并把服务端收到请求和热插拔回调对应起来。当前记录证明调用链到达 IDisplayComposerInterface 的获取函数与注册调用位置，仍需验证底层注册结果和回调交付。 原版指令命中（本地材料：`work/h7-guest/wki-boot/evidence-ic8syt_x/control.stderr.log`；公开包未收录） · guest 串口（本地材料：`work/h7-guest/wki-boot/evidence-ic8syt_x/wki-frame.serial.log:1834`；公开包未收录） · 获取路径反汇编（本地材料：`outputs/reports/H7-WKI-COMPOSER-LOOKUP-20261115.log`；公开包未收录）

### 2026-11-21：首帧阻塞前移到 Binder context manager

修正后的软件断点追踪器恢复了原指令并保留相邻 AArch64 指令，在 RenderService 持续存活的轮次确认：`ProcessScreenConnected(0)` 已执行，客户端仍看到屏幕 ID 全为 `-1`；连接对象查询从未被调用。继续追踪到客户端 `GetRenderService()` 返回空 `sptr` pair，实际查询走 `libsamgr_proxy + 0x20c38` 的 `GetSystemAbility(int)` 非虚 thunk，SA 10 的 `IsOnDemandSystemAbility` 返回 0。

binderfs 失败交易日志给出更早的根因：客户端调用目标为 `handle 0/node 0`，返回 `29189/-22 (EINVAL)`。请求没有到达 `SystemAbilityManagerStub::OnRemoteRequest`。因此 SA 10 的插入日志与客户端取对象失败可以同时成立，下一步必须先证明两端打开同一 binder device 并验证 `BINDER_SET_CONTEXT_MGR` 成功；屏幕管理器、composer 首帧与触摸仍未达到验收。使用新普通节点 `h7-lab-token-20261121-2` 的对照尚未产生对应 transaction，需检查客户端实际 fd/device 和 bind 时序。真机本轮零刷写、零重启，`boot_completed=1`。 [详细交接与工件哈希](H7-RS-PROXY-SAMGR-CONTINUATION-20261121.md)
