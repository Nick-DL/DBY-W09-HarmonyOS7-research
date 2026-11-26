> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# DBY 触摸到 H7 窗口的验证依据

2026-11-15 真机只读 `getevent -lp` 确认 `/dev/input/event2`（`input_mt_wrapper`）是手指触摸设备，X 范围 0–12799，Y 范围 0–20479。`event3` 是手写笔。每次启动用设备名与 ABS 能力重新识别 event 编号。

与已确认的面板 1600×2560 模式对比，原始范围恰好为每像素 8 个坐标单位。若触摸与显示采用同一原生方向，像素坐标为 `floor(raw / 8)`，边界分别为 1599 和 2559。横屏翻转方向需通过真实窗口点击核对。后续优先让 H7 输入栈读取 evdev 轴范围并执行自身映射，避免重复缩放。

WKI `system_system_etc_init_multimodalinput.cfg` 指定 `sa_main /system/profile/multimodalinput.json`，使用 `input` 身份和该服务声明的组。在专用 H7 IPC 环境中验证输入前，需使 SAMgr 可以正常发布服务，并让 H7 窗口系统提供目标屏幕和窗口。执行时记录 H7 进程读取的事件、对应的 H7 窗口状态变化与真机画面。

已提取 donor sa_main、真实 multimodalinput.json 和 libmmi-server.z.so 的静态依赖，178个ELF（含共用 composer 依赖），清单 H7-INPUT-ELF-MANIFEST.json。配置确认系统能力3101和 run-on-create=true。后续以真实 input SA 成功注册和接收触摸为验收；本轮离线提取。

输入库引用 /dev/input 和 /sys/class/input，静态配置现已提取 ability_launch_config.json、exclude_keys_config.json、white_list_config.json、mouse_icons.dat。mmi_device_config.ini 未在供体 system 镜像路径提取到，尚未确认是可选项或来自其他分区。供体账号表已核实 input=6696、tp_host=5000、lcd_host=5200、sensor_host=3033、consumerir_host=5201。下一步需隔离启动 3101 并观察 evdev 读入和 H7 窗口状态，不能把配置提取当触摸验证。

隔离 QEMU 使用供体 AArch64 musl 和已提取依赖执行 RTLD_NOW dlopen，libmmi-server.z.so 返回成功，退出0。日志 H7-MMI-LOADER-QEMU.log，复现 work/run_mmi_loader_qemu.sh。该测试证明库可加载，未启动 SA 3101 或访问真机触摸。

使用原厂 sa_main 与真实 multimodalinput.json 进行 QEMU 入口跟踪。两次打开配置成功，随后尝试打开 /dev/binder 并得到 ENOENT。12秒窗口内未见 libmmi-server 或 /dev/input 被打开，因此库加载通过与从 SA 启动进入输入初始化仍是两个阶段。日志 H7-MMI-SA-MAIN-TRACE.log。下一步真机隔离环境复用专用 Binder 与 SAMgr，观察其注册/加载。

真机合并测试：隔离参数服务器和 UID 5555 SAMgr 启动后，使用供体 sa_main 读取真实 profile，成功打开专用 Binder 并发起 ioctl。sa_main 随后以0退出，跟踪窗口未见 libmmi-server 或 evdev 打开，因此未确认 SA 3101 注册。日志 H7-MMI-STARTUP-DEVICE.log。进程探测了 multimodalinput_trust.json，该路径在供体 system 也未找到，需区分可选文件与实际注册失败。探针入口以实验账号运行，未声称复现完整 input 服务身份。设备 boot_completed=1、uptime 8420 秒，未重启。

真机按供体 input UID/GID 6696 和五组启动，启动器核查实际 UID/GID 后才 exec sa_main。只给专用 Binder 测试节点临时授予 input 访问，结束恢复属主。结果仍读 profile、打开 Binder、正常退出0，未见打开 libmmi-server 或 evdev。日志 H7-MMI-NATIVE-IDENTITY-DEVICE.log。实验只复现 Unix 身份，供体原始 SELinux 域及授权令牌尚未复现；后续须定位 sa_main 的注册返回值。无重启。

输入退出门槛已确认：libsystem_ability_fwk 的 DoStartSAProcess 在 VA 0x174b0 调用 CheckSystemAbilityManagerReady，真机隔离断点 VA 0x174c0 读到 w0=-1，返回发生在输入库装载前。此前 Binder open 与 ioctl 成功只证明传输可用。实验副本已从设备隔离目录恢复为原库。日志 H7-MMI-SAMGR-READY-DEVICE.log。应集中核对 H7 SAMgr 代理握手，避免继续在输入硬件路径上重复试验。设备未重启。

专用 Binder 真机回包跟踪：input-native 的 51 次 WRITE_READ ioctl 均收到 8 字节，以 0x720c（BR_NOOP）开始，随后 0x7205（BR_DEAD_REPLY）。服务就绪检查没有取得可用 SAMgr 远端对象。排查对象应是同场 SAMgr 的 context manager 是否仍有效及 Binder 上下文；不能把 ioctl 返回0视为事务成功。日志 H7-MMI-BINDER-COMMANDS.log。无重启。

SAMgr UID 5555 现在确认为专用 Binder 上下文注册失败。真机 0x4018620d 与回退 0x40046207 均返回 -EPERM；先前 UID 0 在同一节点成功获得管理器。需区分该节点已保留原管理器 UID，与设备运行中的 SELinux 拒绝。未修改安全策略，下一轮使用新建且尚未注册的专用节点验证正常 UID 的首次注册。日志 H7-SAMGR-MANAGER-UID5555.log。

新专用 Binder 484:5 上 UID 5555 首次注册管理器成功（0x4018620d 返回0），证明旧节点的失败与此前 UID 不同相符。复测 input-native 没有 BR_DEAD_REPLY；obs 有 BR_TRANSACTION_COMPLETE 与回复记录，但 sa_main 仍退出0，未打开 MMI 库或 evdev。下一步区分 GetSystemAbilityManager 已有应答与进程注册的服务端返回。日志 H7-SAMGR-FRESH-UID5555.log、H7-MMI-FRESH-IPC-DEVICE.log。无重启，宿主 Binder 未接入。
