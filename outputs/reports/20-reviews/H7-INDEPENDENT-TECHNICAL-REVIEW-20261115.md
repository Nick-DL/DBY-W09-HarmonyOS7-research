> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# DBY-W09 HarmonyOS 7 移植独立技术审查

2026-11-15，北京时间。移植目标保持暂停。本次审查读取 D 盘现有镜像、源码、日志与公开的项目资料，未连接平板、重启或刷写。以下实验仅供恢复目标后执行。

## 1. 建议路线

**继续使用 DBY 自带的内核、设备树、面板和触屏驱动，运行同套 WKI-W10 H7 用户空间。在现有 4.3 上使用隔离环境减少重启，以原厂 recovery 内核和已取证的 DS128 启动环境作为对照。** 图形线上优先把曾在真机填满屏幕的双 plane KMS 后端接进 DBY VDI，同时恢复 H7 服务的正常注册。应用启动和输入应从现在开始准备，避免到首帧之后才发现原生界面无法启动。

这条路有三个独立的通过条件：

1. **服务可被实际客户端使用。** 供体 SAMgr 自行发布就绪。客户端通过隔离 Binder 获得 SA 10，建立并使用真实 H7 RenderService 会话。
2. **真实 H7 帧写到面板。** H7 RenderService 合成的缓冲区，经 DBY VDI、PRIME 导入和 MSM DRM/KMS，到达物理 LCD。至少两个内容不同的帧证明页面能更新。
3. **物理触摸改变真实 H7 界面。** 指定一个可离线使用的原生 H7 页面。手指事件进入 H7 SA 3101，经窗口焦点和命中测试改变页面，采集同一会话里的真机前后画面和输入、渲染、提交日志。

首帧诊断可使用由原生 H7 RenderService 渲染的轻量本地 Surface 客户端。最终界面优先尝试供体设置的本地页面，供体开机向导和 SceneBoard 桌面均是合格的其他目标。具体选择取决于首个能正常启动、无需联网或账号激活的系统页面。既有自绘向导和供体 bootanimation 分别提供板级显示及渲染路径的诊断材料，均缺少最终要求的原生界面交互证据。 自绘向导的原始交付说明（本地材料：`outputs/candidate-final/MANIFEST.md:82`；公开包未收录） · 供体原生界面清单（本地材料：`work/userspace-audit/evidence/listings/system-full.txt:505`；公开包未收录）

## 2. 现有证据与判定

| 环节 | 已证实 | 还需要什么证据 |
| --- | --- | --- |
| 供体 | WKI-W10 / LGRP7 Base 的包内属性同时声明 7.0.0.109(SP6) 和内部 207.0.0.109(SP6)。Base 与 Preload 已复核整包及组件摘要，Cust 独立核对。WKI 经华为资料确认是 MatePad Air 12 英寸第三代。 | 为运行根逐文件记录来源、哈希及实际加载路径。整包哈希用于完整性和复现。保持 W10 的 Base、Cust、Preload 配对。W00 的 system、vendor、chip_prod、sys_prod 摘要与 W10 不同，留作有明确比较项时的对照。 供体摘要（本地材料：`outputs/wki-donor-audit/extraction-findings.md`；公开包未收录） · 组件比较（本地材料：`outputs/wki-donor-audit/README.md`；公开包未收录） · [华为型号和键盘清单](https://consumer.huawei.com/cn/support/content/zh-cn15905486/) · [华为产品规格](https://consumer.huawei.com/cn/tablets/matepad-air-12/specs/) |
| 启动与回退 | 同机正常路径采用 boot 内核及独立 ramdisk，实验 recovery 路径采用 recovery 内核及独立 recovery_ramdisk。原厂内核运行 DS128 的 recovery_ramdisk 已验证，并有回原系统及五个启动分区哈希相符的历史记录。K1 自编内核镜像写入后约 9 秒回 fastboot，连原厂镜像的 fastboot boot 对照也失败。 | 已观察到 K1 启动失败，确切拒绝点仍缺 ABL 直接错误或等价证据。现有自编 Image.gz、模块和补丁继续作为离线材料。归档的旧模块与 compilecheck 构建有 vermagic、CRC 等实际差异。 启动结构（本地材料：`outputs/flash-readiness/flash-and-recovery-analysis.md`；公开包未收录） · K1 实机日志（本地材料：`outputs/flash-readiness/k1-custom-kernel-test.log`；公开包未收录） · fastboot 对照（本地材料：`outputs/reports/H7-ROUND2-20261108-0030.md:10`；公开包未收录） · 恢复记录（本地材料：`outputs/flash-readiness/restore-recovery.log`；公开包未收录） · 模块 ABI（本地材料：`outputs/wki-donor-audit/module-abi-findings.md`；公开包未收录） |
| H7 服务 | DS128 中 H7 PID 1 的参数服务收到供体 SAMgr PID 631 的就绪写入，并见 SAMgr 成功日志。PID 635 的 RenderService 也写入自己的就绪参数，后续约 20 秒退出。对 DS128 原始 hilog 二次解析，约 1,900 条记录命中 display_composer_proxy，其中可见重复 Get；记录的服务启动链不含原生界面生产端。 | 将 DS128 用作已通过参数发布的对照。就绪写入和进程存活只能定位初始化进度，仍需观测服务发布结果、客户端对象和帧。 DS128 SAMgr（本地材料：`outputs/graphics-line-ds128/h7-kmsg-ds.txt:6702`；公开包未收录） · RenderService 写入（本地材料：`outputs/graphics-line-ds128/h7-kmsg-ds.txt:6797`；公开包未收录） · 退出记录（本地材料：`outputs/graphics-line-ds128/h7-kmsg-ds.txt:7070`；公开包未收录） · 启动脚本（本地材料：`work/lead-analysis/make_v116_ds128.sh:17`；公开包未收录） |
| 当前隔离环境 | UID 5555 的供体 SAMgr 已在专用 Binder 上成功注册 context manager。原生动画能拿到 SAMgr 代理，SA 10 查询落到空对象分支。SAMgr 写就绪返回 -14700103，完整 system 参数目录复测结果相同。RenderService 连上参数 socket，却等待 -14700105 超时，尚未发起 SA 10 注册。后续信号 42 在失败清理路径出现。 | 找到写入在客户端失效的首个阶段。区分参数工作区及路径、DAC、供体安全上下文和运行库差异。实机记录过参数文件标签的 filesystem associate 拒绝，尚不能用它单独解释写入返回。 专用 Binder（本地材料：`outputs/reports/H7-SAMGR-FRESH-UID5555.log`；公开包未收录） · 写入断点（本地材料：`outputs/reports/H7-SAMGR-RENDER-FRESH-DEVICE.log:1074`；公开包未收录） · 等待超时（本地材料：`outputs/reports/H7-SAMGR-READY-LIVE-PARAM-LONG.log:4693`；公开包未收录） · 清理路径（本地材料：`outputs/reports/H7-COMPOSER-REGISTRATION-20261114.md:57`；公开包未收录） |
| HDF 和图形接口 | DS131 的 /dev/dev_mgr 路径探测返回 ENOENT，hdf_devmgr 退出。芯片层 HCB 将 composer 与 allocator 分别注册为不同服务。替换 VDI 后，供体的本地 HDI wrapper 已能构造对象，RenderService 通过 DBY composer 枚举了真实面板。 | 确认 allocator 在首帧路径中的真实分配与导入，单独跟踪服务端返回。DS131 对应的是路径探测记录，不能仅凭同轮退出把完整根因定为内核缺少 HDF。短期沿已验证的本地 composer 路径验证同版本 ABI。 DS131 原始跟踪（本地材料：`outputs/graphics-line-ds131/pt131.log:5134`；公开包未收录） · [HDI/VDI 实测](../90-chronology/H7-COMPOSER-REGISTRATION-20261114.md) |
| GPU 与扫描输出 | 供体 H7 用户态下的 Mesa/KGSL 已在 FD650 上画出 16×16 pbuffer 并读回正确像素。DBY 内置面板已枚举出 1600×2560@60，历史 recovery 测试曾完整显示使用双 plane 的日志画面。 | 用 H7 实际 native-window / allocator 缓冲区验证 Mesa 导入、写入、同步与 MSM KMS 接力。此前两项通过证据分别停在离屏和 preinit 自绘。H7 RenderService 的帧进出 compositor 尚无闭环。 离屏原始日志（本地材料：`outputs/wki-donor-audit/gpu-offscreen-device.txt:323`；公开包未收录） · DRM 枚举（本地材料：`outputs/reports/H7-DRM-DISCOVERY-FIXED-DEVICE.log`；公开包未收录） · [双 plane 真机记录](../90-chronology/H7-ROUND16-20261108-1435.md) |
| 触控 | DBY evdev 已识别独立的手指和手写笔设备；供体 input SA 3101 的配置、账号和库可用，原生 libmmi-server 在 QEMU 可加载。实机 sa_main 在加载输入库与 evdev 前退出。 | 取得当前 Binder 环境下 SA 3101 注册和库初始化的直接证据，然后跟踪 H7 进程打开、读取真实事件、绑定 display/window ID。历史 w0=-1 来自后续断点且部分轮次使用旧端点，最终判断应观察实际受测分支或保存返回值的寄存器。 [输入实机记录](../10-milestones/H7-TOUCH-DEVICE-20261115.md) · 供体 profile（本地材料：`work/composer-probe-root/system/profile/multimodalinput.json`；公开包未收录） |

## 3. 启动链与兼容层审查

**隔离路线适合做有因果解释的测试。** 复用现有挂载上的专用 Binder 设备，记录节点设备号、context manager 结果、客户端语义返回和进程实际身份。宿主 Binder、真实块设备、宿主 data、管理接口与供体早期启动保持隔离。保持现有 enforcing 状态，用供体规定的身份和标签初始化路径调查兼容问题。已发生过新建 binderfs 挂载在卸载时的 refcount panic；也有明确的 EROFS inode 路径 panic，以及另一类由实验 init 触发的 sysrq 崩溃。基于这些记录，普通文件提取的测试根和小范围、明确的服务集合有更好的回归价值。旧 h7lab 的自动新建 binderfs 路径暂不作为默认运行入口。 binderfs 原始堆栈（本地材料：`outputs/wki-donor-audit/binderfs-panic-excerpt.txt:2746`；公开包未收录） · 内核故障证据索引（本地材料：`outputs/reports/PROJECT-KNOWLEDGE-20261114.md:159`；公开包未收录） · 现有隔离 runner（本地材料：`work/run_composer_wrapper_device.sh:34`；公开包未收录）

**先做 DS128 对照实验设计，给当前参数线设退出条件。** 对同哈希供体 init、musl、SAMgr、参数及上下文文件，列出两种环境的实际加载路径、模式、进程身份、参数根的挂载类型和标签、H7 参数服务器接收的请求。当前追踪对 openat、connect 有路径筛选且只跟踪所启动子进程，无权限库打开记录只能约束已记录范围。参考 OpenHarmony 中动态加载 SetParamCheck 的一支属于 init 侧初始化，客户端可能走不同路径。本次离线符号核对还发现 libbegetutil 和 libsystemparam 同时导出 SetParameter、SystemSetParameter 与 WaitParameter，SAMgr 直接依赖 libbegetutil，两库都使用 musl 的 InitParamWorkSpace。应按当前各进程的实际绑定和偏移定位写入、读取和服务器处理三端，不能按库名或公开参考直接推断调用实现。先观察一次本来就获授权的写入和新客户端读回，再核对原生 SAMgr 的就绪写入。单一差异已被排除后，停止重复用同一隔离入口补装参数文件；如果只在当前隔离环境遇到这项拒绝，准备一轮 stock-recovery 原生对照。供体策略加载日志、上下文类的存在、AccessToken 节点及某个 ioctl 返回 0，各自只能证明一个阶段。DS128 还记录到同一子系统的其他 ioctl 错误，具体请求号、返回值和受影响服务要配对。 参考 init/client 分支（本地材料：`work/openharmony-init-reference/services/param/adapter/param_selinux.c:85`；公开包未收录） · 跟踪器覆盖范围（本地材料：`work/composer_syscalls.c:135`；公开包未收录） · [供体身份及文件标签](../90-chronology/H7-SAMGR-IDENTITY-AND-PARAM-LABEL-20261115.md) · DS128 AccessToken 日志（本地材料：`outputs/graphics-line-ds128/h7-kmsg-ds.txt:6351`；公开包未收录） · [OpenHarmony init](https://github.com/openharmony/startup_init)

**Recovery 有价值，但旧候选与旧 runner 必须先过审。** 复查发现两条独立的 misc 写入路径：DS128 的 preinit 会打开真实 misc 写日志环并清理 BCB，旧测试脚本的 fastboot 自愈分支也会写 misc。历史报告所称的“只刷 recovery_ramdisk”只描述镜像刷入目标。新候选应把诊断输出迁到已经核对允许的日志目标，固有 BCB 行为与项目主动写入应逐项区分，撤掉脚本额外写 misc 的路径。同时核对写后失败也能从可用通道恢复，按分区逐一校验写入前文件、设备端暂存及恢复回读的长度和摘要。当前恢复脚本用本地文件现算两个预期摘要、ADB push 后未验证暂存文件，并在混合输出中以字符串查找摘要。这些是可在主机侧审查并补足的具体缺口。原系统 4.3 的实机基线及已核对的分区镜像是本项目的回退依据，解 BL 之前的备份与官方整包分别另存。下一版应有独立的超时处理和单次启动的阶段日志，记录返回原因及最近通过阶段；早期日志用已允许的持久位置，USB/HDC 仅在确有调试收益且独立验证后加入。 DS128 preinit（本地材料：`work/harness-v2/build/ds128/h7_preinit_ds128.c:1210`；公开包未收录） · DS128 实机 BCB 记录（本地材料：`outputs/flash-readiness/test-ds128.log:13`；公开包未收录） · 旧自愈分支（本地材料：`work/flash-session/run_recovery_test.ps1:45`；公开包未收录） · 旧恢复脚本（本地材料：`work/flash-session/restore_recovery.ps1:13`；公开包未收录）

**应用启动可能是下一个独立的硬门槛。** 预先按 WKI profile 画出“参数与 SAMgr → foundation 的 BMS/AMS/WMS → appspawn 启动原生进程 → 窗口 Surface + MMI”的依赖和失败码。固定 HAP、HSP、预装列表、产品 overlay、资源配置和独立 data/metadata。DS128 确实用过宿主文件系统内的 loop 供体镜像；特定目录及文件在那次启动能读到，并不能外推到重建后的 userdata、加密目录、应用预装或完整数据迁移。DBY 基线虽有标准 fs-verity，仍要验证 H7 扩展代码签名与原版 HAP 的接受路径，以及 appspawn 的 cgroup、命名空间、AccessToken 和权限语义。可用合规的原版包做正例、公开的测试件做拒绝对照。若必要功能在原厂 recovery 内核缺失，并且可通过已授权启动渠道部署的内核仍未建立，就把这个缺失接口作为项目风险记录，先明确其是否阻断所选页面，再决定内核回移的范围。 供体挂载与权限审查（本地材料：`outputs/wki-donor-audit/startup-design.md`；公开包未收录） · 窗口与桌面依赖（本地材料：`work/lead-analysis/desktop-chain/service-chain-table.md:24`；公开包未收录） · DBY 配置（本地材料：`outputs/baseline-20261107/kernel.config:6334`；公开包未收录） · [Linux fs-verity](https://docs.kernel.org/filesystems/fsverity.html)

本次从原始 HAP 的 module.json 核对了两个候选。Settings 的导出主入口为 com.huawei.hmos.settings.MainAbility，HwStartupGuide 的主入口为 com.huawei.hmos.hwstartupguide.MainAbility，两者都声明 phone 和 tablet。Settings 声明 132 项权限，HwStartupGuide 声明 31 项；权限项数量不能当作启动依赖数。首个真实页面可先以 Settings 的本地子页作候选，再按实测的启动条件在它和供体向导间调整。两包的运行时服务和签名安装仍待真机验证。 原始 HAP 文件清单（本地材料：`work/userspace-audit/evidence/listings/system-full.txt:389`；公开包未收录）

## 4. 显示和触控的实施重点

### 先接板级 KMS，再接真实 H7 帧

当前 composer Commit 的实质是 PRIME 导入、ADDFB2 和 legacy SETCRTC。**这段代码还没有继承 ds38/ds39 已经验证的双 plane 提交方式。** 早期真机曾出现 SETCRTC 返回 0、屏幕只露顶部一条的情况，同一个 framebuffer 分给两个 mixer 的双 plane 才获得整屏。应复用历史算法，从当前 connector、CRTC 和 plane 能力发现有效布局，保留 1600×2560@60 单一模式。历史 plane ID 和左右 800 的拆分是对照数据，能力发现与实际布局需在目标运行环境复核。也要审查 recovery 的屏幕日志子进程是否还持有 DRM，一次实验只由一个显示端提交。正常 4.3 历史快照中 Qualcomm composer 持有 DRM master；隔离环境能枚举 panel 与能接管扫描输出是两件事。在得到真实 H7 帧前先维持现有显示，随后选择已确认可恢复的显示交接，或者在原厂 recovery 内核环境把屏显让给单一 DBY VDI。 现有 Commit（本地材料：`work/graphics-vdi/prototype/src/composer_dby.cpp:331`；公开包未收录） · 旧双 plane 后端（本地材料：`work/boot-image/h7/fb_screen.h:930`；公开包未收录） · [历史整屏验证](../90-chronology/H7-ROUND16-20261108-1435.md) · [Linux KMS](https://docs.kernel.org/6.14/gpu/drm-kms.html) · [DRM 用户态接口](https://docs.kernel.org/6.10/gpu/drm-uapi.html)

在 H7 侧先请求整屏客户端合成，选择已证实的单 plane 线性 RGBA/RGBX 一类缓冲区格式，再用同一个真实 H7 客户端测出屏前后的一致性。这里的单 plane 指缓冲区像素存储，物理 KMS 仍可用两个显示 plane 扫描同一缓冲区。优先复用已有 Mesa/KGSL 对照，但仍需验证经过 allocator 的真实 native-window 分配、导出和 GPU 写入。记录尺寸、行跨度和单位、DRM fourcc、plane offset、modifier、缓冲区身份、fence 状态及返回码。当前 buffer 原型用 card0 创建 dumb buffer，Mmap 返回生产者地址，缓存维护接口大多直接返回成功；这些对跨进程、缓存一致性和真实 GPU 消费方都未验证。实现中应按 FD 与缓冲区生命周期显式管理，避免重复提交沿用旧 FB。当前回调由 Commit 事后触发，若 RenderService 在提交前等待首个 VSync，需提供可观测、可停止的初始时序，并将真正的提交完成信号用于释放 buffer。等到至少两帧真的更新后，再投入 120 Hz、UBWC、多层硬件合成、亮度和电源状态。 buffer VDI（本地材料：`work/graphics-vdi/prototype/src/buffer_vdi_dby.cpp:49`；公开包未收录） · 缓冲区导入与 KMS（本地材料：`work/graphics-vdi/prototype/src/drm_backend.cpp:216`；公开包未收录） · [现有客户端合成记录](../90-chronology/H7-CLIENT-COMPOSITION-20261114.md) · [Mesa Freedreno 文档](https://docs.mesa3d.org/drivers/freedreno.html)

### 原生动画保留为诊断，优先准备轻量帧源和真实页面

实机已证明供体 BootAnimation ELF 能链接、运行和查询 SAMgr。它还等待 SA 10 和 RenderService 就绪。离线 ffprobe 显示供体视频为 H.264 Main、2800×1840、60 fps、8.02 秒，另有 AAC 音轨。即使读到素材，也可能再引入供体媒体服务、解码、缩放和旋转。先用原生 H7 图形 API 的小型首帧生产者隔离这几项，再用 Settings、HwStartupGuide 或 SceneBoard 验收真实界面。原生动画若作为辅助检查，应一起验证产品目录的 JSON、视频和实际配置解析。DS128 的 phone 路径告警说明产品变体选择值得验证，不能据这条告警直接定因。使用 WKI tablet 的平板布局和资源，另行适配 DBY 的物理尺寸、密度、方向及输入坐标。 供体素材路径（本地材料：`work/graphics-line/software-fallback/data/h7-graphics-survey3.txt:4`；公开包未收录） · 已提取素材（本地材料：`work/bootanimation-donor/cust_bootvideo.mp4`；公开包未收录） · DS128 配置告警（本地材料：`outputs/graphics-line-ds128/svc-render.log`；公开包未收录） · WKI 平板图形配置（本地材料：`work/render-config-root/system/variant/tablet/base/etc/graphic/graphic_config.xml`；公开包未收录）

### 复用 DBY evdev，从触屏一直追到窗口

现在能在主机上固定输入事件测试样本和坐标预期。恢复实机后先用实际设备名、ABS 范围、slot 和 tracking ID 重识别手指设备，区别笔设备。随后证实 SA 3101 活着并消费完整触摸帧，WMS 把事件派发到正确窗口，再由 H7 实际界面响应。优先沿供体输入栈接 DBY evdev；若它确实只走供体 HDF path，再评估窄设备适配层，保留 H7 MMI 与 WMS 的事件处理。至少测一个不对称位置，识别横竖屏轴交换或翻转问题。实机证据采用同一会话编号的用户手指视频、H7 窗口/事件 ID、前后帧与 DRM 提交标记。ADB 注入或自绘页面只用于对照。 [DBY 触屏能力与 SA 3101](../10-milestones/H7-TOUCH-DEVICE-20261115.md) · [Linux 输入协议](https://docs.kernel.org/input/event-codes.html) · [OpenHarmony 窗口管理](https://github.com/openharmony/windowmanager)

## 5. 参考项目能迁移的经验

| 项目 | 对本项目有用 | 边界 |
| --- | --- | --- |
| 三星 SM-G986N / y2q HarmonyOS 6 | 同为骁龙 865、Adreno 650 和 4.19，优先借鉴 allocator/PRIME 分配路径、缓存一致性对照、SA/应用启动分层、HDC 和可回退的实机取证。其 A13 曾把无 master 时的导出定位到具体节点，A29 用真实扫描缓冲区的 64 字节对齐破坏证实缓存问题。对 DBY，第一个可借鉴测试是同一真实 DMA-BUF 在 GPU 写入后立即及延时读回，并核对实际 scanout。 | 三星能部署自己的内核并迭代，使用 H6 手机供体且板级拓扑不同。不能从同 SoC 推导 DBY 的 ioctl 语义、双 DSI、应用安装路径或启动权限。 [三星阶段记录](https://github.com/Janlaywss/SM-G986N-Rom-Space/blob/main/docs/HARMONYOS_6_CHECKPOINT_20261030.md) · [三星 A29 原始技术记录](https://github.com/Janlaywss/SM-G986N-Rom-Space/blob/main/docs/HARMONYOS_6_A29_GEM_FLUSH.md) |
| 小米平板 6S Pro / sheng HarmonyOS NEXT | 平板产品形态设计最贴近。借鉴 /compat 层的源码和配置分离、原始 donor 文件哈希与补丁输入核对、按接口和场景记录真机验收。该项目报告桌面、触摸及 Mesa/Turnip/Zink 可用，且明确区分已验证功能与硬解、WebView 等缺口。 | 使用 5.15.178 GKI 及 boot/init_boot/vendor_boot 布局，用户数据方案也不同。公开验证页明确原始设备日志和屏幕内容未随仓库发布，故本审查将其作为作者实机记录而非本机复现。 [小米项目](https://github.com/AnyHarmonyOSNext/anyhmos_xiaomi_sheng) · [源文件索引](https://github.com/AnyHarmonyOSNext/anyhmos_xiaomi_sheng/blob/main/docs/SOURCE_MAP.md) · [验证范围](https://github.com/AnyHarmonyOSNext/anyhmos_xiaomi_sheng/blob/main/docs/VERIFICATION.md) |
| DBY-W09 同板项目 | robyy10 的 HMOS 3.0 4.19 树适合核对板型、驱动及编译修复。yunsmall 的 HMOS 4.2 资料可提供同板内核版本差异、模块 ABI 和崩溃观察线索。工具箱有 DBY 备份输出及恢复资料，可辅助核对现有基线。 | 主项目运行的是 4.3 的特定内核，源码可构建、其他时间戳模块可用、备份导出、启动镜像能加载是独立验证项。生产候选仍依赖正常启动验证和正确的模块 ABI/签名。 [robyy10 编译资料](https://github.com/robyy10/DBY-W09) · [yunsmall 的同板版本资料](https://github.com/yunsmall/DBY-W09_kernel_hack) · [工具箱备份说明](https://github.com/fanyantao4110/HUAWEI_MatePad11_Tool_Kit_GUI#9008-备份输出说明) |

## 6. 恢复目标后的试验顺序

| 顺序 | 操作计划 | 通过条件及分支 |
| --- | --- | --- |
| 0 · 仅主机 | 固定 stock 基线、DS128、候选合成代码与供体资产。做一份可重建的统一 manifest，含实际加载路径和 native ABI，审查 runner 及镜像的主动写入、状态恢复、超时和日志收集。绘制 Settings/向导的最小启动链。同时准备双 plane 后端的离线测试与真实 H7 Surface 客户端。 | 以原始 DS128 镜像的 SHA-256、对应构建和分区读回为锚点；明确区分实机标签和计划文件标签。故障分支测试应覆盖写入前 hash 不符、异常退出、日志缺失、无法复位，包含设备外 dry-run。 |
| 1 · 当前系统，无重启 | 同一开机内执行参数服务与 Binder 语义对照。使用一个可复建的 H7 运行根，独立时限和进程归属核验。记录 SAMgr 自己的就绪写入、另一进程读回或等待返回、SA 10 真实会话，随后才运行帧源。 | 先通过服务语义，再观察两个不同的 H7 客户端缓冲区和首次 Commit。可在未接管面板时验证 allocator、GPU 和 buffer 交接。若仍卡在隔离环境特有的权限或挂载差异，而 DS128 已确认同键成功，下一步进入一轮已审查的 stock-recovery 对照。 |
| 2 · 一次 recovery 批量验证，按需 | 使用原厂 recovery 内核，整合已有的无重叠后端、只读供体镜像和独立实验数据；同一启动依次采集 PID 1、参数服务、SAMgr、RenderService、allocator、输入 SA 及 KMS 阶段。验证后回到原系统并读回基线。 | 只有当候选的实际分区写入范围、谁持有 DRM、异常如何回退都经过审查，才使用实机。以自然启动的 SAMgr、真实 SA 10 客户端、双 plane H7 帧三组证据决定续做哪个分支。若只拿到就绪写入，进入帧/图形诊断；若框架尚不能运行，保留首帧结果并跟踪具体 HAP/SA 的失败点。 |
| 3 · 接真实系统界面及触控 | 通过供体 appspawn/BMS/AMS 启动一个本地 H7 系统页，将底层触摸接给 3101 并经 WMS 派发。验收动作选择点开子页、返回或一次明显的状态切换。 | 同一次实机测试中，用户手指引起原生页面状态变化，设备画面与 H7 渲染、窗口、输入、DRM 记录互相对应。再次验证清理和原系统恢复。 |

关键顺序是 **先将 DS128 参数成功和现有本地 composer 能力放进同一个可重复环境，并把 DBY 双 plane 输出接进真实缓冲区路径**。若需要新内核，首次原生应用加载实际缺失的 ABI 才决定回移内容；若首帧仅卡在硬件所有权，优先处理恢复路径和单一显示所有者；若已出帧而触控失败，优先跟踪 3101 与 WMS 的实际事件流。其余硬件功能按是否挡住所选真实页面决定顺序。现有证据不足以给出可靠的完工日期，阶段以可复测的运行证据推进。

### 备选方案与切换条件

- **原厂 recovery 上的 H7 运行环境。** 当同源的 H7 服务在 4.3 隔离根重复卡在宿主环境差异，而历史 DS128 能正常发布时，用新候选做一次受控对照。若这一轮缺少 SA 10 注册或真正的帧，按最早失败的阶段拆解，避免用更多重启反复试同一个假设。
- **由 4.3 持有面板的显示传输。** 如果 H7 已能生成稳定、可识别的完整缓冲区且 4.3 上的 DRM 交接暂不可控，可以评估由宿主的受控全屏窗口消费 H7 像素，同时保留 H7 RenderService 的合成证据。它可以证明真实 H7 内容到达物理面板，直接 KMS 提交仍是独立缺口。触控仍须证明真实手指事件交给 H7 MMI/WMS 并改变原生界面状态。此路径需要另做缓冲区生命周期与显示一致性验证，目前无实现。
- **新内核及完整原生启动。** 只有在现有内核的某个接口有可重复的功能失败，并能证明该接口是所选原生页面的必要依赖时，再做具体回移和受支持的启动渠道验证。HDF 整体移植、全面 GPU 后端适配、长期 USB 控制与硬件功能恢复各有独立验收，优先级由它们对真实系统页面的依赖决定。

## 本次复核边界

已在主机重算 DS128 recovery_ramdisk 的 SHA-256 为 5b83baa7561e391d733c5b2d07aa3390b69b1ba00431ec9c95b3a1fdde998fb8，与构建及历史回读一致；重读原始 hilog 和启动日志；核对了历史双 plane 实验、当前 Commit 源码及恢复脚本。DS128 实机日志里的时间戳与主机采集时间有差异，跨文件对时以同一镜像、运行编号、PID 与单调时间为主。11 月 15 日较晚的动画和权限四阶段试验部分原始日志在平板临时目录，本轮引用已记录的实验结果和本地产物，没有重新连接或拉取。这些结果应在下一次授权实机时连同哈希一起归档。目标状态仍为暂停。

