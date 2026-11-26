# 结论更正与常见误读

| 旧判断 | 最新证据/正确解释 | 接手影响 |
| --- | --- | --- |
| VDI CreateLayer 四参、SetLayerBuffer 六参，校验 PASS 即正确 | 实际 WKI 服务只向 VDI 传三/四参；旧实现写不存在的 x3 指针导致 SIGSEGV | 采用窗口/compositor 里程碑及当前源码；不要恢复旧生成器 override |
| RS 没有 AllocMem/Commit，整条链不存在 | 后续本地 allocator、NativeWindow、真实 CLIENT_BUFFER 已成功 | 早期“卡死”是快照，不可作为现阶段否定证据 |
| SA10 插入或 Binder ioctl=0 就能使用 | 对象、交易、认证与客户端解包需分别验证 | 必须查询真实服务对象并加不存在 SA 负例 |
| Binder 交易根本没到 SAMgr | 后续已在同一轮看到请求/回复、token/handler 与权限门 | 不混用不同轮次的 -EINVAL |
| 没有某个 interpose/断点日志就是函数没执行 | 内部/虚调用可不经 PLT；旧断点器还会停住原代码 | 使用可靠对照点、真实调用结果与未修改的运行对照 |
| Watchdog 可忽略或必须关闭 | SA 查询重试导致主循环延迟；原版3901后 65s 观察内恢复 | 保留看门狗，修前置依赖，记录观察窗口 |
| 自绘 OOBE、色条、BootAnimation 诊断素材可作为系统界面验收 | 仅自有 UI 或真实组件的诊断绘制 | 必须启动真正系统页并完成实体交互 |
| recovery 用原厂内核就会补全 H7 权限表 | boot/recovery 配置相近，均只处理部分 AccessToken 命令 | 换启动环境不自动补内核接口 |
| kernel compilecheck 成功即能刷/加载原厂 ko | vermagic/CRC 与启动证据不支持 | 不发布为可刷镜像 |
| 模块名 phone_settings 表明不能运行平板 | Settings HAP 同时声明 phone/tablet | 应按真实资源/设备配置验证 |
| 名字带 Mock 的服务必为伪造 | libsms 的 MockSessionManagerService 是供体原版生产组件 | 核对源码/构造/注册/Publish，不凭名字推断 |
| 旧 handoff 的 blocked/paused、PID/节点/授权就是当前状态 | 后续目标已调整并继续；现场状态随开机变化 | 以当前目标和现场核验为准 |

本表不抹掉历史报告。原报告仍保留在分级目录，涉及错误 ABI 的快照额外加了醒目更正。
