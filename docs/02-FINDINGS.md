# 已验证成果与证据边界

| 成果 | 证据与入口 | 能证明什么 / 还不能证明什么 |
| --- | --- | --- |
| recovery 启动通道 | [C5 里程碑](../outputs/reports/10-milestones/H7-BRINGUP-MILESTONE-20261108.md)；`work/boot-image/h7` | 五份供体文件系统挂载、switch_root、二阶段 init 入口；不是完整启动 |
| 原生用户态和 GPU | [独立审查](../outputs/reports/20-reviews/H7-INDEPENDENT-TECHNICAL-REVIEW-20261115.md)；`work/dby_gpu_probe.c` | H7 musl + Mesa/KGSL 在 Adreno 650 离屏绘制；未替代面板验证 |
| 线性 RGB 缓冲 | `buffer_vdi_dby.cpp`、`buffer_gpu_probe.cpp` | 两种尺寸、GPU/CPU 读回与 PRIME/ADDFB2；只涵盖受限格式和用法 |
| allocator 本地 passthrough | [缓冲里程碑](../outputs/reports/10-milestones/H7-LOCAL-BUFFER-PASSTHROUGH-20261122.md) | 原版 mapper/allocator 与 DBY 分配器衔接；不要求假造远程服务对象 |
| NativeWindow 跨进程两帧 | [NativeWindow/EGL](../outputs/reports/10-milestones/H7-NATIVEWINDOW-EGL-PROGRESS-20261122.md) | 真正 Request/Map/Unmap/Flush；完整系统页仍未起 |
| 参数监听修复 RS 存活 | [SA3901 里程碑](../outputs/reports/10-milestones/H7-PARAM-WATCHER-RS-LIVENESS-20261122.md) | 主循环启动约 15.770s → 3.735s；两轮 65s 内正常派发 watchdog，不是禁用看门狗 |
| 真实 H7 原生画布像素 | [GL 像素](../outputs/reports/10-milestones/H7-NATIVE-GL-PIXELS-20261122.md) | 三张 1600×2560 RGBA；原版 BootAnimation/Drawing 绘制诊断素材，不是系统 UI |
| 原版 SA4606/4607 与合成 | [窗口/compositor](../outputs/reports/10-milestones/H7-WINDOW-SERVICES-COMPOSITOR-20261122.md) | 原版服务触发真实图层和两次 CLIENT_BUFFER，修复 VDI ABI；提交明确停在 NO_PANEL 分支 |
| 原版 AccessToken 与身份 | [新增归档](../outputs/reports/10-milestones/H7-ACCESSTOKEN-CHECKPOINT-20261126.md) | 六个角色由原版 API 生成身份，3503 可查询，SDK 查到正确 Token；权限正例仍 -1 |
| 触屏能力识别 | [触摸依据](../outputs/reports/10-milestones/H7-TOUCH-DEVICE-20261115.md) | 手指 ABS 范围与面板像素约 8:1；不代表 H7 MMI/WMS 已接通 |

## 最有复用价值的技术细节

- 验证真实调用层级再定 ABI。WKI 服务实际向 VDI 传 `CreateLayer(display, info, outId)` 三参数，`SetLayerBuffer(display, layer, buffer, fence)` 四参数。HDI 的 cacheCount 不下沉为 VDI z-order。
- 收到 Binder ioctl 成功、SA 插入日志、甚至取得对象是不同层证据，必须分别验证。日志观测失败也不能单独证明代码未执行。
- 首帧前的 78 次 SA 查询重试可以累积超过 watchdog 期限。补参数监听服务后无需关闭 watchdog 即可继续。
- NativeBuffer 的有效分配、跨进程 fd 导入、映射生命周期、DMA-BUF 同步必须一起测试。不能信任对端 BufferHandle 中的虚拟地址/GEM 值。
- 原版动画读图失败出在 EOF 仍调用零长度 `memcpy_s` 并获得 34；只在核实的调用点处理零字节操作，真实拷贝与绘制仍由供体完成。
- 供体 `MockSessionManagerService` 是真实生产组件名称，不能因为名字含 Mock 就当成本项目伪造服务；其用途仍须按实际注册、Publish 和客户端行为确认。

## 构建标识与可复测性

已核实 composer 构建 SHA256：`bbd201b51af0ab678d7cacc37f32931bd7514f4895ed150b66e7f420d395b6af`。
已核实 buffer/import 构建 SHA256：`2b1abe9c31931079254b3a21860cb48d193a5faffe2baaf8a3977ab5feb742e1`。

不同编译器、路径或后续源码可能生成不同字节；不能仅对不上旧 hash 就判失败，也不能只对上导出名就声称 ABI 正确。应复做对应范围的实际调用。

公开 `evidence/` 只有结构化计数、哈希与像素摘要；原始日志/帧未公开。摘要无法让第三方独立重算原始结果，接手者应按相同方法重跑并保存自己的原始证据。
