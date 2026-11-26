> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 最小服务链：真实参数监听服务消除 RS 启动超时

日期：2026-11-22。项目：`D:\MatePad11\HarmonyOS7-DBY-W09`。
当前工作目录：`work/rs-event-audit-20261122`。前序记录：`H7-NATIVEWINDOW-EGL-PROGRESS-20261122.md`。

## 结论与验收范围

**本轮补入 WKI-W10 原版参数监听 SA3901，RS 主循环启动延迟从 15.770 秒降至 3.735 秒，并在两轮 65 秒观察中各正常派发 13 次 watchdog 检查。没有禁用 watchdog，没有吞掉退出请求。** 两轮由实验预设的 timeout 到期结束，返回124；未再出现先前约25秒的 hicollie 主动 `_exit(0)`。

真实 H7 NativeWindow 两帧 Request/Map/Unmap/Flush 仍成功，客户端退出0。原生 BootAnimation 对照能创建并绑定 EGLContext，但20秒观察超时，composer 仍没有 CLIENT_BUFFER/PREPARE/COMMIT。

最终目标尚未达到：未显示真实 H7 系统页面，未向物理面板提交 H7 合成结果，未验证实体手指改变页面。不能把两帧 producer 提交、动画就绪参数或 EGLContext 创建当成这些要求的证明。目标继续有效，仍沿“选项1补齐最小服务链、选项2承担 recovery 上屏”。

## 已实测的因果链

1. WKI libc 的基础 pthread 条件变量测试正常：约101ms唤醒，signal/join/destroy均成功。它仅验证该基本路径，不能证明全部新内核接口兼容。
2. watchdog 注册的是 RenderService 主 EventHandler，间隔5000ms。其 `XCollie Watchdog Task` 返回入队成功；后续 EventRunner::Run 使用同一队列。
3. 原版 EventRunner::SetLogger 的实际派发日志显示检查任务最终确实得到派发，后面继续处理了 vSyncTask。此前仅靠 SendEvent/DistributeEvent 符号拦截时“没有 EVENT_EXEC”不能证明没有执行：库内部调用未必经过可插桩符号。
4. 主线程启动前存在78次200ms等待。供体 `libsamgr_proxy.z.so` 的实际调用位置是 GetSystemAbilityWrapper 返回地址0x22260；反汇编确认 SA id 保存在w20。仅记录寄存器和原调用、不改行为的 `usleep_origin.S` / `local_allocator_wait_policy.cpp` 识别到3901、1912、1909。
5. 官方编号表分别对应参数监听、并发任务、内存管理服务。3901存在于供体镜像，原版 sa_main/profile/libparam_watcher 可直接用于补齐。
6. 专用 `param_service_launcher` 设置已有实验 Native Token并明确打印目标 `/system/bin/sa_main`。exec前后内核读取均为671783669，证明身份保留到真正的sa_main进程。没有增加新的 SAMgr/RS 安全补丁；沿用既有隔离实验副本。
7. `sa_query_probe` 调用原版 SAMgr CheckSystemAbility：3901先空后取得真实service对象；999999反例仍空。这是就绪判据。之后RS启动的3901轮询消失，主循环在约3.7秒内启动，周期检查恢复。

| 同轮证据前缀 | 主循环相对首次检查入队 | watchdog派发 | 主动退出请求 | 结束原因 |
| --- | ---: | ---: | ---: | --- |
| event-dispatch | 15.769560150s | 1 | 2（_exit与其_Exit链） | hicollie提前退出 |
| param-query | 3.735357602s | 13 | 0 | 预设65s观察到期 |
| param-animation | 3.730618697s | 13 | 0 | 预设65s观察到期 |

测量保存在 `measured-summary-20261122.json`。65秒内可正常处理检查，不代表已完成长期稳定性测试。

## 原版参数服务与复测入口

供体文件来自既有 `work/h7-guest/wki-ext4/system.img`：

- `system/profile/param_watcher.json`：SA3901，原版libpath为libparam_watcher.z.so，run-on-create。
- `system/lib64/libparam_watcher.z.so`，106104字节。
- 原版sa_main沿用已有实验根中的29384字节版本。

核心新材料：

- `param_service_launcher.cpp` / `build_param_identity.sh`：新建专用启动器，支持明确的目标及参数，设置身份并exec；失败会打印errno。
- `param_identity_trace.cpp`：构造阶段仅用内核ioctl读取自身Token，避免提前调用IPC单例。不要恢复早期构造阶段查询IPCSkeleton的版本。
- `sa_query_probe.cpp` / `build_sa_query.sh`：使用已核对的WKI sptr返回ABI和ISystemAbilityManager代理的+112调整thunk；原版CheckSystemAbility处理真实请求。探针短时进程内持有引用，退出时由进程清理。
- `event_dispatch_trace.cpp` / `build_dispatch_trace.sh`：原样转发公开调用，并通过官方Logger记录实际任务派发。
- `local_allocator_wait_policy.cpp` / `usleep_origin.S` / `build_wait_policy.sh`：保留原fast policy，记录确切SAMgr重试位置的w20值，不改变200ms等待。

已测试入口：

```powershell
& 'D:\Program Files\platform-tools\adb.exe' -s DEVICE_SERIAL_REDACTED shell "su --no-pty -c 'unshare -m -f /data/local/tmp/h7-private-mount-exec /system/bin/sh /data/local/tmp/h7-rs-event-audit-20261122/run_param_query_foreground.sh > /data/local/tmp/h7-rs-event-audit-20261122/param-query-run.out 2>&1'"
```

该入口用于NativeWindow。动画入口改成 `run_param_animation_foreground.sh`，对应 `param-animation-run.out`。两者均使用完整Mesa/KGSL环境、原版RS来源、自有buffer import VDI、timed软件VBlank与禁止面板提交构建。不要并发运行共享实验根和Binder的脚本。

`run_param_query_device.sh` 已验证3901的真实查询，但其旧SA10就绪判据仍读诊断文本；后续应采用 `run_param_animation_device.sh` 已测试的 SA10 CheckSystemAbility 判据。原始原生窗口成功轮的脚本语义保留供复现，只修正了“网络/PID命名空间也隔离”的错误注释；实际只使用 `unshare -m -f`。

实验后立即拉回 root/render-permission-{run,client}.log、vendor/log/dby-composer-trace.log 和专有运行日志，避免下一轮覆盖。设备暂存 `/data/local/tmp/h7-rs-event-audit-20261122`。构建在WSL沙箱外执行；当前Ubuntu与Clang21.1.8可用。

## 重要诊断修正

- **不能用假/dev/kmsg文件中的insert SA文本作为服务就绪证据。** 各进程打开普通文件后可能从不同文件偏移写入，互相覆盖。曾将实际已启动的参数服务误判为READY=0。最终以真实3901查询及不存在服务反例纠正。新动画入口也将SA10改为真实查询。
- **不要假定旧h7_render_samgr_token_launcher支持任意目标参数。** 一次旧启动器轮次出现render_service的配置日志，不能证明sa_main身份或参数服务启动；这轮不纳入成功证据。新启动器明确打印目标并有exec后观测。
- Init观测库放在fast policy前面会改变fast policy看到的调用方，可能影响其针对HDI返回地址的限定。最终成功轮保持原policy在前，通过专门的usleep入口捕获原始寄存器。event-origin/event-sa轮次仅作诊断，不替代最终成功基线。
- 部分库内部符号拦截未命中，不应据此认定函数未执行。优先使用公开Logger、实际代理查询或经过指令位置核对的观测。
- 3901服务对象及其对RS初始化的改善已证实；参数Watch回调派发、全部权限及通知正确性未验证。Hilog仍有供体不认识宿主magisk上下文的告警，应结合具体返回值继续核实。

## 图像插件准备与原生动画边界

新增 `image-runtime`：提取供体extplugin、imageformatagent元数据及7个真实库，按实机现存库计算缺失依赖后补入libavifimpl、libheifimpl、librawplugin、libtextureEncoderCL及libdav1d_ohos。来源/哈希见image-runtime/image-runtime-manifest.json。仅在私有挂载中接入。

这些配置和依赖已准备并参与原生动画轮次；本轮没有ImageSource/ExtDecoder成功解码证据，不能说PNG解码链已经验证。动画使用既有诊断用bootanimation-skip-rs-wait及/bootpic.zip，启动/结束参数均写入成功，EGLContext创建/绑定成功，20秒后实验客户端timeout。composer仍只有热插拔/模式/VBlank记录。动画和诊断图片不是最终系统页面验收。

## 下一步方向

1. 沿保留的原生BootAnimation调用链定位为何没有真正请求/绘制帧：核查zip内容及格式、实际选择的播放分支、RequestFrame与FlushFrame、渲染线程返回及事务处理。先确认本轮尚未被调用的路径，不再重复研究已经证明可工作的事件队列与基本条件变量。
2. 检查原生窗口树与display节点依赖，继续准备真正Settings所需的ScreenSession/WMS/foundation/appspawn/BMS/AMS链。Settings供体清单和HAP仍在system-page-bootstrap-20261122；未启动Settings。foundation profile中仍引用libwms.z.so，其供体实际来源/挂载映射仍需确认。
3. 1912和1909的缺失仍会引起部分重试；不能断言无影响，但已不阻止本轮RS进入并维持主循环。优先按实测关键路径补齐，避免为了压缩延迟广泛跳过服务查询。
4. 获得真实H7输出缓冲及消费证据后，合并recovery双plane DRM/KMS提交与触屏观测，继续完成真实系统页和实体手指交互。显示后端最终仍用recovery，不在正常Android会话接管显示。

## 实机结束状态与证据

本轮未重启、刷写、接管宿主显示，未增删BinderFS节点。专用节点仍为1e4:6，恢复root:root0600。最终宿主samgr942、QTI composer1194存活，没有剩余本轮render_service或param_watcher。6个关键传输文件主机/设备SHA256逐项一致；见postflight-20261122.json。

完整阶段日志都以对应轮次前缀保存在 `work/rs-event-audit-20261122`；原生窗口成功轮有param-query-{run.out,client.log,render-permission-run.log,ready.log,watcher.log,hilog.log,composer.log}，动画轮同样使用param-animation前缀，另含sa10-ready.log。

源码核对依据：[EventRunner公开接口](https://github.com/openharmony/notification_eventhandler/blob/master/interfaces/inner_api/event_runner.h)、[Logger接口](https://github.com/openharmony/notification_eventhandler/blob/master/interfaces/inner_api/event_inner_logger.h)、[任务派发实现](https://github.com/openharmony/notification_eventhandler/blob/master/frameworks/eventhandler/src/event_runner.cpp)、[watchdog任务](https://github.com/openharmony/hiviewdfx_hicollie/blob/master/frameworks/native/watchdog_task.cpp)、[SA编号](https://github.com/openharmony/systemabilitymgr_samgr/blob/master/interfaces/innerkits/samgr_proxy/include/system_ability_definition.h)。本地upstream副本与供体二进制、原始日志分别保存；上游源码用于核对接口，不能替代本机二进制和实测。
