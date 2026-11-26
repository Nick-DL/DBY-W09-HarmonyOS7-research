> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# WKI H7 composer 注册与调用边界

从供体 HCB 解出的 `work/userspace-audit/evidence/hdf/hdf_default-hosts-table.txt` 将 `display_composer_service` 和 `libdisplay_composer_driver_1.0.z.so` 配对到 `composer_host`。`allocator_service` 单独属于 `allocator_host`。RenderService 日志中的 `display_composer_proxy` 是请求侧组件名，服务发布应以 HCB 中的注册名为准。

`work/graphics-vdi/abi/composer_driver.txt` 显示 driver 通过 `driverDesc@@1.0` 暴露给 HDF，导入 `V1_5::IDisplayComposer::Get(bool)` 和各版本的 `DisplayComposerStub`。`composer_service_1_5.txt` 则给出 `LoadVdiSo`、`LoadVdiAdapter` 和 `dlsym`。因此 VDI 替换发生在 donor 服务实现内部。单独替换两个 VDI 文件无法建立缺失的 HDF host 或服务发布。下一项测试应将服务对象构造与 IPC 发布分开，先验证能否在隔离用户空间通过 donor 的 HDI passthrough 构造 composer 实例，再研究 RenderService 能否使用该路径。

已用 WSL `llvm-objdump` 核对真正 WKI VDI 的 `GetDisplayCompChange` 调用 ABI。入口 `0xb2a5c` 接收 x0/x1/x2 并转发到 `0xb90d4`；`0xb9310` 至 `0xb9324` 对 x1 对应对象的 +8/+16 读取 end/capacity，追加 32 位元素。这与 DBY 原型的三参数及 vector 布局相符。hmos2sweet 源码同时有一个内部四参数数组回调，属于另一层，不能用它替换 WKI 导出签名。客户端合成枚举值和实际缓冲区仍需运行验证。

本轮未执行设备命令。后续先在无 Binder 的隔离加载环境验证服务对象构造与 VDI 加载，之后再验证发布及真机面板输出。验收仍要求真实 H7 界面与触摸引发的状态变化。

## RenderService 的本地 composer 调用点

`libcomposer.z.so` 的 `HdiDeviceImpl::Init` 在 `0x11b90` 将 true 传入 `IDisplayComposerInterface::Get(bool)`。供体 wrapper 在 `0x23278` 仍将 false 传给底层 `IDisplayComposer::Get(bool)`，对象为空时以 10 ms 间隔重试。wrapper 自身的 bool 在后面的 `0x232f0` 用于另一段初始化。只修改 libcomposer 调用者的布尔值无法选择本地实现。

`work/stage_local_composer_hdi.py` 为固定 SHA256 的 WKI wrapper 生成实验室副本。它仅把文件偏移 `0x22278` 的 `mov w0,wzr` 改成 `mov w0,#1`，保留 wrapper 自己的参数含义。重新反汇编确认了该调用点，副本 SHA256 `7dd859ea5be0525497f11886acc41baccab1428ca03b7a6f8ea11cad22c3c4a7`。原始供体文件和设备未改动。

下一步在 QEMU 中通过 wrapper 入口验证 `LoadHdiImpl` 能按其实际库路径找到已验证的工厂，同时记录随后的命令队列初始化。当前只验证了二进制修改，没有证据表明 wrapper 或 RenderService 已通过这条路径完成初始化。

## Wrapper 实测

`work/composer_wrapper_probe.c` 使用 AArch64 x8 间接返回寄存器调用与 RenderService 相同的 `IDisplayComposerInterface::Get(true)`。在 QEMU trace 中，修改后的 wrapper 实际打开供体 composer service，再打开 DBY VDI。两次 `/dev/ashmem` 打开失败，最终返回空对象，退出 3。日志 `H7-COMPOSER-WRAPPER-QEMU.log`。

DBY-W09 当前系统有 `/dev/ashmem`（10:54）。以 `work/run_composer_wrapper_device.sh` 在独立 mount/network namespace 和 chroot 中绑定该设备及三个基础字符设备，运行同一探针。真机同样返回空对象并退出 3，日志 `H7-COMPOSER-WRAPPER-DEVICE.log`。这个结果还不能区分 ashmem ioctl、命令队列协商与其他初始化条件。下一步应提取真机侧 open/ioctl 返回值，并定位 wrapper 在 `0x23320` 所调用初始化函数的失败分支。此实验未创建 binderfs、未接入 DRM，也未刷写或重启。随后 `sys.boot_completed=1`，uptime 2513 秒。

### 真机共享内存核对

跟踪 `composer_syscalls` 自行启动的子进程。真机上两个 ashmem FD 的 SET_NAME (`0x41007701`) 和 SET_SIZE (`0x40087703`) 均返回 0，后续相关 mmap 返回有效地址。wrapper 仍返回空对象并退出 3。日志 `H7-COMPOSER-WRAPPER-DEVICE-TRACE.log`。这排除了 QEMU 所见的 ashmem 缺失及这四次 ioctl 失败作为真机原因。下一步定位共享队列描述符交接和服务侧初始化的返回值。用户已明确允许实机调试，需合并涉及重启的实验；本轮在现有开机状态完成。

## 更正：真机 wrapper 初始化通过

断点采集证实 InitSMQInfo（VA 0x23960）与 wrapper 队列初始化（VA 0x235f4）都返回 0。此前的空对象结论源于探针读错返回位置：外层接口通过 x0 返回，只有内层 Get 使用 x8 间接返回。修正后，真机隔离探针返回非空对象并退出 0。日志 H7-COMPOSER-WRAPPER-DEVICE-X0.log；本轮无需重启。后续验证真实 RenderService 调用与合成、显示、输入。

## 真机 RenderService 启动验证

离线从供体镜像提取 193 个 ELF 到普通文件目录，合入已核验的 HDI wrapper 和 DBY VDI。隔离根仅绑定 ashmem、null、urandom、random。真实 render_service 在该隔离根运行至 12 秒超时，复测记录到 libcomposer、修改后的 HDI wrapper 和 proxy ELF 成功打开，并请求 /dev/binder（ENOENT）。10 秒跟踪内未观察到打开本地 composer service、VDI 或 ashmem，因此不能把 ELF 加载当成进入 composer 调用。配置文件 graphic_config 和 sys_prod 的显示配置也缺失。日志 H7-RENDER-LOCAL-COMPOSER-DEVICE.log、H7-RENDER-LOCAL-COMPOSER-OPEN.log。下一步补齐供体图形配置，并调查 RenderService 在进入显示初始化前对 IPC 的明确依赖。真机仍 boot_completed=1，本轮未重启。

## 图形配置与参数 workspace 单独验证

从供体提取 tablet graphic_config、display_manager_config、hgm_policy 三个 XML 并加入真机隔离根。RenderService 打开 tablet graphic_config 成功，InitParamWorkSpace 返回 0，随后运行至 10 秒超时。仍记录 /dev/binder ENOENT，窗口内未见本地 composer service 或 VDI 打开。报告 H7-RENDER-LOCAL-COMPOSER-CONFIG.log。继续调查前置 IPC，配置与 workspace 不足以单独推进到 composer。没有重启，boot_completed=1。

## RenderService Binder 首次调用栈

真机无重启跟踪得到 render_service VA 0xccd4 → IPCObjectStub::OnFirstStrongRef → IPCProcessSkeleton::GetCurrent → SetMaxWorkThread → GetRemoteInvoker → BinderConnector::OpenDriver。首次 Binder 打开来自本地 IPC stub 的强引用初始化，不是默认 composer 查询。此次仅确认调用来源，尚不能证明此失败是唯一阻塞。原始日志 H7-RENDER-BINDER-CALLER.log，符号表 H7-RENDER-BINDER-SYMBOLS.txt，脚本 work/symbolize_render_binder.py。第一次带 params 重复初始化时用户态退出 139，随后使用已存在的 workspace、不重复初始化时跑到超时并取得调用栈。本轮设备仍 boot_completed=1，未重启。

## RenderService 已进入本地 composer

加入供体 sys_prod graphic_config 后，真机跟踪记录 RenderService 成功打开 donor composer service 和 DBY VDI。随后在 RSScreenPreprocessor::Init → RegHwcDeadListener → HdiDeviceImpl::RegHwcDeadCallback 时触发用户态 SIGSEGV。PC 映射到 wrapper VA 0x24f40；这里在经 AsObject 获取远端对象的路径中解引用虚表。故障证据 H7-RENDER-FAULT-DEVICE.log 与 H7-RENDER-FAULT-SYMBOLS.txt。正常路径缺少远端 composer 对象是目前首要假设，后续需核对现场寄存器并让本地实现按明确的接口契约返回不支持远端死亡通知，再观察显示枚举。此前晚采样落在图形 XML 解析中的 hilog/参数读取，不能将耗时直接归因于 Binder 等待。设备仍 boot_completed=1，uptime 3492 秒，本轮无重启。

## 本地 composer 死亡通知处理

隔离 wrapper 的 AddDeathRecipient 改为对本地对象返回 false，避免访问远端对象。真机未再触发此前 SIGSEGV，RenderService 随后退出170。反汇编表明 RSScreenPreprocessor 在 RegHwcDeadListener 返回错误时结束初始化。第二份隔离副本仅让该调用的失败继续到其他显示回调，仍得到170，没有发现打开 DRM。追加 exit syscall 跟踪未捕获所跟踪主线程的退出调用，需检查进程其他线程及后续 HWC 回调返回。两处修改均由脚本校验供体哈希，仅部署到测试目录。

## HWC 回调结果

供体 RegHwcEventCallback 导出在 VA 0xb5610 消费两个参数。将 DBY VDI 从 -5 空桩改为保存回调和上下文，暂未产生 HWC 扩展事件。构建通过。真机隔离 RenderService 在 VA 0x5d5990（HWC event 注册后）和 0x5d59a8（idle VBlank 注册后）分别用独立断点观测，两者 w0 均为 0。无断点运行仍出现状态170，所以两次返回值均非该退出原因。断点试验均恢复隔离目录中的正常实验副本。下一段关键路径是 RSScreenPreprocessor::ScheduleTask 调度的显示初始化任务，需抓取其线程与退出路径。设备未重启。日志 H7-RENDER-HWC-EVENT-RESULT.log、H7-RENDER-VBLANK-IDLE-RESULT.log。

## 终止原因与真实服务注册门槛

PTRACE_EVENT_EXIT 和最终 wait 状态均为 0x2a。170 是跟踪器编码的 128+42，不是应用正常退出码；退出栈在 VSyncReceiver 析构 close → fdsan_close_with_tag，经 libc exit 清理时被信号42终止。另一个无重启的断点实验在 RenderService VA 0x5c2eac 直接观测 SAMgrRegister 返回 false，故 Init 走失败清理；不能把退出信号当作显示回调失败。日志 H7-RENDER-EXIT-EVENT-DEVICE.log、H7-RENDER-SAMGR-RESULT.log。下一步补齐隔离 H7 SAMgr 发布和真实客户端连接；不会伪造注册通过。断点副本已恢复为常规实验副本。

## 面板发现准备

DBY VDI 现在在注册有效 hotplug callback 时初始化 DRM 并在发现面板后通知 H7。能力/模式查询会传播发现失败。按本地 DBY 内核头修复 DRM modeinfo 字段顺序、GETENCODER/GETCRTC/ADDFB2/PRIME 请求号，优先使用当前 encoder。离线构建及 ELF 检查通过。真机 sysfs 证实 DSI 已连接且列出 1600x2560 的 60/120 Hz 模式，但 --check --no-master 仍失败，open/GETRESOURCES 错误原样传播后结果仍为 -1，应继续区分 connector/encoder/CRTC 各阶段；未尝试获取 master 或上屏。日志 H7-DRM-DISCOVERY-DEVICE.log。

## 真机 DRM 枚举通过

前版二次 GETCONNECTOR 复用了内核已填充的 count_props，却仍提供空 props 指针。现在在同一次请求提供 mode 和 encoder 缓冲区，count_props 保持初始化值，且保留实际 ioctl 错误。修正后 --check --no-master 退出0，真机枚举 1600x2560@60。证据 H7-DRM-DISCOVERY-FIXED-DEVICE.log。该检查未调用 SETCRTC，下一步验证 H7 hotplug 通知和真实合成缓冲区。

## 真机 VDI 面板连接回调

composer_hotplug_probe 在隔离目录通过真实供体 service 工厂加载 DBY VDI，再从 VDI 导出注册探针回调。真实 DSI 枚举后，注册返回0，收到一次 display=0 connected=1，探针退出0。直接由纯C探针加载 VDI 曾因 _Znwm 未解析而失败，必须由 donor 服务提供真实 C++ ABI 环境。日志 H7-VDI-HOTPLUG-DEVICE.log。此次接收者是探针，H7 RenderService 回调、缓冲区提交和触摸尚未通过；下一步经供体服务的高层注册走同一通知路径。无重启、无 modeset。

## RenderService 到真机内置面板

render drm-discovery 模式仅把 DRM 节点绑定到实验目录。真机 RenderService 经供体 composer service 和 DBY VDI 打开 /dev/dri/card0，GETRESOURCES (0xc04064a0)、GETCONNECTOR (0xc05064a7)、GETENCODER (0xc01464a6) 全部返回0。日志 H7-RENDER-DRM-DISCOVERY.log。此路径到达真实 DRM 枚举；日志没有 SETCRTC，仍在 SAMgr 注册缺失后清理并收到信号42。设备 boot_completed=1、uptime 4548秒。

IPC 后续候选：在已有宿主 binderfs 上分配独立设备是标准 UAPI，公开内核源树普通设备路径初始化 refcount，已知 panic 则在新挂载的 binder-control 被回收时。设备 context 与控制节点生命周期不同。当前只做了源码和运行挂载状态核对，未创建节点。需先确认运行内核与源树对应行为、UAPI 长度及独立 context，再决定是否进行一次不重启的隔离 SAMgr 试验。

## 专用 Binder 上的 H7 SAMgr

在现有 binderfs 上通过标准 BINDER_CTL_ADD 创建普通 h7-lab-dedicated 节点，设备号 484:4，宿主 binder 保持 484:1。未新建 binderfs 挂载。真机隔离根只绑定该端点为 /dev/binder，donor samgr 成功打开并完成上下文管理器 ioctl (0x4018620d)，随后停在 binder_thread_read。宿主 samgr PID957仍在。timeout未及时清除PID命名空间内实验进程，已核对 /proc/PID/root 并仅结束实验 PID28889，跟踪器收尾。下次合并 SAMgr 和 RenderService 需用明确的子进程 PID 清理，不依赖 timeout 单独回收。专用节点仍保留供复用，未重启。H7-BINDER-ALLOCATE-DEVICE.log、H7-SAMGR-DEDICATED-DEVICE.log。

## SAMgr + RenderService 同场实验

设备隔离环境共用 484:4 专用 Binder，运行脚本 pair 模式按 PID 清理 SAMgr，宿主 samgr 957 保持运行。RenderService 的 Binder open、传输 ioctl 与 DRM 枚举通过，仍收到终止信号42。用供体反汇编定位 SAMgrRegister 首先调用 WaitParameter（5秒），未通过时不会进入 GetSystemAbilityManager。断点 VA 0x5c3c4c 实测返回 -14700104；可定位到 ready 参数握手，而非证明 SAMgr 进程未启动或服务发布被拒。SAMgr 二进制包含 bootevent.samgr.ready。下一步接通独立参数服务并验证 SAMgr 自己发布 ready，再检查真实 SA 注册。日志 H7-SAMGR-RENDER-PAIR.log、H7-SAMGR-READY-RESULT.log。未重启。

## 独立供体参数服务器

校验供体 init SHA 后生成 param-only-init 副本，保留 donor CRT，main 只调用参数服务初始化和事件循环。首次在旧 workspace 上启动发生用户态 SIGSEGV，栈在 InitParamWorkSpace 内 dlopen。改为每轮保留旧 workspace 到临时目录并创建新工作区后，实际生成 paramservice socket，服务进入 epoll。pair param-server 已在同一隔离根依次启动参数服务、SAMgr、RenderService。RenderService 仍在枚举面板后出现信号42，尚未复测 WaitParameter 返回值，不能断定 ready 已发布。日志 H7-PARAM-FRESH-TRACE.log、H7-PARAM-SAMGR-RENDER-DEVICE-FRESH.log。独立跟踪测试的超时遗留进程已按核实的隔离根和 PID 终止。没有设备重启。

## 活跃参数服务下的 ready 等待结果

新跟踪记录 RenderService 两次连接隔离 paramservice socket 均返回0。22秒窗口在等待结束前被截断，34秒窗口到达 WaitParameter 返回断点：-14700105（公开头定义 SYSPARAM_WAIT_TIMEOUT）；未运行参数服务时为 -14700104（SYSPARAM_SYSTEM_ERROR）。说明参数端点已可连接，SAMgr 就绪值仍未满足。下一步应跟踪 SAMgr 自己的参数写入请求与服务器返回，不应假设 socket ready 等于参数发布成功。日志 H7-SAMGR-READY-LIVE-PARAM-LONG.log。脚本在试验结束后恢复非断点 RenderService 副本，并按 PID 清理参数服务和 SAMgr。

## SAMgr 写入返回值

断点 VA 0x53500 观察 donor SAMgr 的 SetParameter 返回 -14700103（权限拒绝），未观察到该进程连接 paramservice。已从原始供体提取并通过 LoadParamsFile 加载 samgr.para.dac，重测仍为同一错误。供体规则要求 samgr:samgr，当前实验服务由 root 启动。下一步按 donor 服务配置核对 UID/GID 及参数标签初始化，再用正常授权身份测试。此次未伪造 ready 值或关闭权限检查，设备未重启。日志 H7-SAMGR-READY-WRITE.log、H7-SAMGR-READY-WITH-POLICY.log。

## SAMgr 供体身份复测（11月15日）

供体账号表确认 samgr UID/GID 5555，服务配置的补充组为 1000、1065、3009、5555。专用 Binder 节点以组5555、0660供隔离服务使用。启动器按该配置降权并校验；早期脚本错误地用宿主 proc 读取命名空间 PID，已修正为读取隔离 proc，同时修正 arm64 setresgid 调用号。最终日志 H7-SAMGR-DONOR-IDENTITY-NAMESPACE.log 实证 UID/GID 和补充组均正确。RenderService仍进入信号42清理，未再次断点核对 SAMgr 写入码，所以不能断定当前失败原因完全相同。下一步同时确认写入、读取和注册返回。无重启。

## 正常 UID 下的参数写入诊断

通过已校验的 5555 UID/GID 启动 donor SAMgr，断点捕获 SetParameter 仍返回 -14700103。跟踪记录 param_sec_dac 成功映射，param_selinux 不存在，断点之前没有观察到连接 paramservice。当前证据指向客户端检查，尚未证明具体是 DAC 查找、SELinux 标签初始化还是其他供体差异。下一步核对供体参数标签的初始化路径和依赖文件，沿正常授权路线复测。日志 H7-SAMGR-DONOR-READY-WRITE.log。无设备重启。

## 加载供体参数标签依赖

从供体提取 libparaperm_checker.z.so（依赖 libsec_shared、libselinux、libc），按二进制内路径将原始 system/vendor parameter_contexts 放进隔离目录。真机 SAMgr 首次成功打开并映射 param_selinux。SetParameter 从 -14700103 变为 -14700104，仍未观察到它连接参数 socket。日志记录多项按上下文命名的参数区文件缺失。供体参考源码区分 create、init/open 和 permission 阶段，当前实验 main 没有执行后两步；下一步核对供体的正常标签初始化调用及失败状态。未修改宿主 SELinux 策略，未重启。日志 H7-SAMGR-DONOR-PARAM-LABELS.log。

## 供体参数服务原有阶段复测

反汇编确认 init 调用 0x7fe40，包含标签 init/open；0x7fe78 调用 permission 后启动参数循环。隔离入口按 InitParamService → LoadSpecialParam → 加载 donor samgr DAC → StartParamService 执行。服务 socket 正常，SAMgr 断点值由 -14700104 变回 -14700103。补全工作区阶段推进了初始化，正常权限检查仍拒绝实验身份。下一步区分 UID/GID 已满足时缺少的授权上下文，并单独推进缓冲区同步与输入适配。未改宿主策略，未重启。日志 H7-SAMGR-NATIVE-PARAM-INIT.log。
