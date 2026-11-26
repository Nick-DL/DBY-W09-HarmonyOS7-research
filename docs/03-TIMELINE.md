# 完整研究时间线

本表按实验阶段排序，不能以文件修改时间或 ROUND 数字跨系列比较。`H7-GOAL-STATUS-20261115.md` 后续多次追加，文件名日期不是其所有内容的日期。

| 阶段 | 主要研究与结果 | 转向理由 |
| --- | --- | --- |
| 11-07：材料与基线 | 解锁/root 后的 4.3 为实际基线；固定 WKI 平板供体；下载完整性/组件核验；项目迁入 D 盘 | 解锁前备份不能当作当前分区快照；恢复依赖已核验的官方基线 |
| 11-07～08：recovery/二阶段 init | 自定义 initrd，处理 BCB、fscrypt、稀疏 loop minor、挂载 flags、early deadman；C5 进入原版二阶段 init | 证明入口，不证明完整系统启动；避免反复刷写同类候选 |
| 11-08～09：内核/早期服务 | 多轮 Kconfig、模块 CRC、参数/驱动缺口、header/boot 对照 | compilecheck 不等于可启动；自编译内核与原厂模块兼容不足 |
| 11-09～14：用户态/GPU/显示 | 供体 Maleoon GPU 栈不适配 DBY；采用 Mesa/KGSL；composer wrapper 和 VDI；recovery 双 plane 实验；自绘 OOBE 原型 | 自绘页不能计作 H7；正常系统内实验室更利于减少重启 |
| 11-14～15：独立审查 | 复核启动/回退、隐藏 misc 写入、原厂内核 ABI、输入与应用链、缓冲同步 | 主线收敛为原厂内核 + 同版用户态 + 真实系统页 + 双 plane |
| 11-15～21：身份/Binder/HDF/输入 | SAMgr、NativeToken、参数标签、SA5100、输入 SA3101；隔离/QEMU 对照；客户端代理与交易跟踪 | ioctl 基础 GET 成功不代表权限表 ABI 完整；请求抵达服务端后继续查权限门 |
| 11-21～22 清晨：显示 26 轮 | 取得 RS 对象、connect token、UIContext/节点和 ProducerSurface；HDI/VDI 调用探查 | 缓冲、VSync、显示控制和服务缺失需要分别解决；一些 ABI 推断后来被推翻 |
| 11-22 后续：本地缓冲与 EGL | allocator passthrough、NativeBuffer/NativeWindow 两帧、完整 Mesa 库；改进跨进程导入 | 缓冲链已出现实证，不能继续沿用“从未分配”的旧判断 |
| 11-22 后续：SA3901/原生像素 | 原版参数监听缩短 RS 启动；定位原生动画 EOF；读回三张真 H7 画布诊断帧 | 前进到真实绘制，但诊断帧仍非系统页 |
| 11-22 后续：窗口与合成 | 原版 SA4606/4607；实际调用纠正 VDI ABI；两轮真实 CLIENT_BUFFER | 具备继续接系统页和面板的条件，尚未完整显示 |
| 11-22 最后：AccessToken | 六角色身份生成/内核读回、SA3503 与原版 SDK 查找成功；权限正例失败 | 先定位定义/特性路径与权限装载；foundation/Settings 尚无成功启动证据 |
| 11-26：交接发布整理 | 107 份历史报告分级归档；补最新检查点；方法/源码与固件内容分开；本地 Git 仓库 | 供外部研究者按证据接手；没有新增 UI 完成结论 |

[完整报告索引](../outputs/reports/00-START-HERE.md) 给出每份快照的时间、主题和优先级。较早计划中“下步移植参数驱动”“只差某一服务”“已 blocked/paused”等描述，须与最新证据和当前目标分开理解。
