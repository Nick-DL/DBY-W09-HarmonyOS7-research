> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 NativeWindow、EGL/Mesa 与调度进展（2026-11-22）

## 目标与事实边界

目标仍是 DBY-W09 物理面板上的真正 H7 可交互系统页，并以实体手指改变状态。当前没有系统页上屏、实体触摸或最终验收结论。继续“选项1补齐最小服务链，选项2承担 recovery 实机上屏”。本轮及前轮均取得了实机证据，属于进展，不是阻塞审计中的无进展轮。

前序 [原版 mapper 本地分配报告](H7-LOCAL-BUFFER-PASSTHROUGH-20261122.md) 已证明 OH_NativeBuffer 和 RS ProducerSurface::RequestBuffer。当前进一步确认两帧真实 NativeWindow 跨进程 Map/Unmap/Flush、原版 H7 EGL 包装层到完整 Mesa 的初始化、RS 创建/绑定多个 EGLContext，并定位新的 watchdog 问题。

## 本轮已验证结果

1. 原生 H7 NativeWindow 从真实 RS ProducerSurface 创建成功。geometry/format/usage/timeout 设置均返回0，1600×2560、RGBA=12；实际 usage 变为0x50b，由框架增加了 composer 标志。
2. 正式 DBY buffer VDI 改为进程内记录 GEM/映射所有权，接收 fd 后 PRIME_FD_TO_HANDLE→MAP_DUMB→mmap。两个真实跨进程缓冲区均 Map=0、Unmap=0、Flush=0，客户端 completed=2、正常退出0。此证据证明生产者侧传输与提交，**不等于 RS 已消费或合成帧**。
3. 64×64、1600×2560 的公开 OH_NativeBuffer 本地分配测试各做3次 Map/写入/Unmap/重映射，字值保留；两项拒绝测试也通过，矩阵 failures=0。
4. 原版 H7 EGL 包装层和 Mesa 直接调用均 eglInitialize=1、EGL1.5、eglGetError=0x3000。RS 实际 eglCreateContext 和 eglMakeCurrent 均成功，多个工作线程完成上下文绑定。该证据限于 EGLContext，不能单独替代 H7 Drawing::GPUContext 或实际 RS 像素输出证明。
5. 原版 composer HDI 确实调用 RegDisplayVBlankCallback 和 SetDisplayVsyncEnabled(true)。新增可选软件 VBlank 后，已核实前两次间隔16.852083、16.970417毫秒。RS 随后也会主动关闭 VSync。不能再沿用“缺少 CreateVSyncConnection 桩”或“没有注册 VBlank”的旧推断。
6. RS 仍没有出现 CLIENT_BUFFER / PREPARE / COMMIT 路径证据。Hiview watchdog 的 HandleWaitedFullState 调用 _exit(0) 结束进程，约在本轮启动后24–27秒；不是正常完成。
7. 一轮受控快照包含36个自身实验 RS 线程。采样时主线程在 EpollIoWaiter，RSUniRenderThre、RSSubThread0 和 CompThread_0 都在 EventQueueBase::GetEvent / NoneIoWaiter 条件等待。单次等待快照不证明死锁或内核 futex 不兼容；下一步应确定被 watchdog 判断超时的任务名及事件入队/唤醒。

## 从失败到修正的具体证据

### 原版 EGL 包装层为何返回空

最初 RSMainThread::SetFrameInfo 在 VA0x4539f4 访问 this+0xf10 的 HgmRenderContext 空对象。原始 RS 库 SHA256 为63d8e82fa8455fe6288d8b6f5e1db8894f9c2498406bbec5086836e69c480113。反汇编发现 RSMainThread::Init 在 GPUContext 为空时会提前返回，尚未执行后面的 HgmRenderContext 构造。不要通过跳过崩溃指令代替完整初始化。

当前 RS 隔离根此前没有 kgsl-3d0/ion 绑定，也没有完整 Mesa 及其依赖。补节点和3个 Mesa 文件还不够：独立 EGL 对照直接报告缺 libdrm.so。将已验证 loader 根的 lib64 以 /mesa-deps 绑定，并放在 H7 系统库之后后，Mesa 直接调用初始化成功。

H7 包装层仍失败。库加载追踪与 EglWrapperLoader::LoadVendorDriver 证明，它还要求 libGLESv1_impl.so，然后 GLES2、GLES3。复用现有 hmos2sweet patches/11-gpu-mesa 的同一套5文件后，原版包装层与直接 Mesa 都成功；无需改原版 EGL。

完整文件在 `work/buffer-chain-audit-20261122/mesa-complete`，来源和哈希见 mesa-complete-manifest.json。库与原先已验证3文件同一构建；GLES1为真实实现，未用空桩冒充。

EGL_CHAIN 原始对照依次是 egl_chain_probe.trace.log、egl_chain_probe.deps.trace.log、egl_chain_probe.complete.trace.log。原版 libEGL.so 实机 SHA256 21614ff11db80afbae658e0fe8c911d1932c00a95337741ea19bce79a9db765e。

### 跨进程 Map 修正

旧 VDI Mmap 只返回 handle.virAddr，收到 IPC 句柄 virAddr=0，所以公开 Map 返回50002000。旧 FreeMem 还会把 reserve[0] 的发送方 GEM 名称当成本进程名称。

源码现使用128项进程内记录和原子锁：本地 AllocMem 记录创建的 GEM/地址；外来 fd 通过 PRIME 导入后映射；FreeMem 只释放本进程记录，别名 GEM 名称去重关闭；不以 IPC 携带的地址或 reserve[0] 作为本地所有权证据。Unmap 对外来映射撤销 CPU 映射，本地初始映射保留到 FreeMem。缓存维护、元数据和更长时间的资源稳定性尚未因此自动完善。

正式构建为 `work/graphics-vdi/prototype/build-map-20261122/libdisplay_buffer_vdi_impl.z.so`，SHA256 2b1abe9c31931079254b3a21860cb48d193a5faffe2baaf8a3977ab5feb742e1；审计目录 vendor-import 为实机使用的副本。

### 缺失远端 allocator 的重试延时

只返回远端 IAllocator::Get(false) 为空仍保留工厂501次10毫秒轮询。新的 scoped fast policy 只跳过已核实 Get 工厂中的这些休眠：在指定 HDI 库、usecs=10000、返回VA偏移 b578/ceb4/f2f8/11b88/14ff4 同时匹配才生效；其他休眠原样转发。原始 HDI/mapper 的分配仍真实运行。

该策略使两帧申请/映射/提交和客户端退出0得到验证，但 **没有消除 RS watchdog**。不得将它视为整个超时问题已解决。硬编码位置只对应当前 WKI 原始二进制，换供体须重核。源码与构建在 local_allocator_fast_policy.cpp / build_fast_policy.sh。

### VBlank 和休眠系统调用号

现有 composer 只有登记与 enabled 状态，没有回调发送。新增 DBY_SOFTWARE_VSYNC 编译选项用真实 pthread 线程提供约60Hz回调，Deinit 时停止并 join。WKI HDI 符号的回调类型 PFvjmPv 验证为 (uint32_t,uint64_t,void*)。

首轮还暴露旧 syscalls.h 错把 nanosleep 定义为115：ARM64 asm-generic 的 nanosleep 是101，115是不同参数 ABI 的 clock_nanosleep。首轮实际间隔小于1ms，不能引用为60Hz成功。该常量已正式改正，加入休眠失败退出保护；最终 timed 轮才是正确节拍证据。原始头文件留在 syscalls.before-sleep-fix.h。

最终软件节拍构建 `build-soft-vsync-timed-20261122/libdisplay_composer_vdi_impl.z.so`，SHA256 0958ca2e52a18c4280ce2aea761375ec21ee82080d7529423f771003a76fde08。它同时定义 DBY_NO_PANEL_COMMIT：正常系统实验中不取 master、不提交面板，若到达 Commit 会明确返回 NOT_SUPPORT 并记 PANEL_COMMIT_DEFERRED。真正 recovery 面板轮必须使用另行审查的实际提交构建。

## 当前调度堵点与诊断入口

exit_request_trace.cpp 仅观察并继续真实 exit/_exit/_Exit 请求，未拦住退出。栈确定来自 libhicollie WatchdogTask::HandleWaitedFullState → EvaluateCheckerState → RunHandlerCheckerTask → WatchdogInner::Start。

去除逐系统调用追踪，正常直接运行仍重现，所以不能只归因于 ptrace 的时序开销。延时策略改快后、增加正确 VBlank 后，仍有此 watchdog 退出。不得凭 exit=0 或 SA10_READY=1 宣告长期运行正常。

rs_thread_snapshot.cpp 只短暂 attach/读取/立即detach 自身项目进程。运行脚本检查父子PID、项目 chroot 的设备号/ inode 和 cmdline。设备没有可用 task/children 文件，最终改用 ps PPID 查询。rs-thread-snapshot.log 是最终正确采样；早期未取到快照的轮不能当作空线程证据。

关键日志前缀：fast-discovery-* 是无软件VBlank的成功两帧；soft-timed-* 是正确软件VBlank、两帧、快照；thread-RSUniRenderThre.log / thread-CompThread_0.log 可用 symbolize_trace.py 解析。

另用供体原生 BootAnimation 做独立调用路径对照：其 EGLContext 也创建/绑定成功，但20秒测试超时，RS仍被同一 watchdog 退出，未出现 compositor 客户缓冲区。对应 original-animation-*。它仍是诊断对照，不替代最终系统页。该轮只为动画设置了 bms.ready 等实验参数，不代表真正 BMS 已启动。

旧 libhilog_dicttrace.c 的直接 strlen(fmt) 在 HgmCore 日志 ABI 上崩溃；nativewindow-gpu-logshim-* 留作反例，已经撤下。若继续取格式日志，必须先使用有边界、容错的读取，不能直接复用旧 shim。

## 推荐下一步

1. 先确认 watchdog 的具体 task/name/interval 与关联 EventHandler：可对公开 Watchdog::AddThread 做仅记录的参数转发；不要通过吞掉 _exit 或空返回关键渲染方法假装进展。
2. 对比事件入队、唤醒及执行。采样栈普遍处在事件等待，需要原生 pthread cond signaling 的小型对照和 EventHandler 自身的任务执行对照；只有具体失败后才归因于旧内核 futex/计时 ABI。
3. 核查真正消费回调、RS 事务和显示节点树；同时保留原生动画对照，避免只围绕手工 C++ ABI 探针打转。进入真实 CLIENT_BUFFER 后保存输出缓冲/渲染证据，再合并 recovery 双plane上屏。
4. Settings/foundation 准备可并行在主机继续。不能用单个图形测试页或动画降低最终目标。

首选当前复测入口：run_soft_vsync_timed_foreground.sh，内部 run_rs_soft_vsync_timed_device.sh；正常直接启动、原版 SAMgr既有实验副本、原始RS、完整Mesa、mapper、import VDI、fast policy、EGL/退出观测、受控快照。所有脚本仍在审计目录，不要并发运行共享同一实验根/Binder端点的轮次。每轮立即拉回 root/render-permission-{run,client}.log 和 vendor/log/dby-composer-trace.log，避免被下一轮覆盖。

## 真正 Settings 系统页的准备

`work/system-page-bootstrap-20261122` 已保存原始 foundation.json、aa、sa_main、appspawn，Settings HAP 的 bundle/ability/页面路由摘要与来源哈希。Settings 7.0.0.451 的 module 名虽为 phone_settings，但 deviceTypes 明确同时有 phone/tablet；不能据 module 名把它误判成手机专用。

入口 com.huawei.hmos.settings / com.huawei.hmos.settings.MainAbility。主路由含 pages/home/SettingsHome、多个显示/深色模式/电子书模式页等。保持原供体字节码和 tablet 配置；具体本地页参数尚未完成动态验证。

foundation 核心服务含 BMS401（显式依赖3503）、WMS4606、ScreenSession4607、AMS180、AppMS501、DataObserver182、CES3299。已提取 libbms、libappms、libdataobsms、libcesfwk_services，以及 platformsdk 下的 libabilityms、libscreen_session_manager。libwms 的来源尚需继续定位，不能当作整个供体没有 WMS。六项核心库的 DT_NEEDED 和当前 lab 缺口见 foundation-core-dependencies.json；尚未启动或安装 Settings。

## 本轮设备状态

全部在同一正常开机内完成，没有 reboot、分区写入、接管宿主显示或 BinderFS 新建/卸载。结束核验 uptime59234.35秒，宿主 samgr942 / QTI composer1194 均在；所有实验进程结束。既有专用 Binder 为 /dev/binderfs/h7-lab-token-20261121-2，1e4:6，root:root0600。WSL经获准的沙箱外调用正常，可用原 Ubuntu Clang21；输出和研究材料均在D盘项目内。
