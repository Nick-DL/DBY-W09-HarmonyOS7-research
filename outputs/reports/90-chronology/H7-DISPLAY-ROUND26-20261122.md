> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

> **ABI 更正：本报告的 VDI 四/六参数推断已被实际服务调用推翻。当前 CreateLayer 三参数、SetLayerBuffer 四参数，见窗口/compositor 里程碑。**

# H7 显示链路第二十六轮：阻塞点确认与结论

生成时间：2026-11-22 09:40（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND25-20261122.md](H7-DISPLAY-ROUND25-20261122.md)

---

## 1. 本轮最后一个实验：单独调 Commit

`h7_composer_present` 先单独调 `Commit(display 0, &fence)`（不需要 layer）：

```text
STEP iface=…                接口可以拿到
STEP dumb rc=0 …            缓冲区分配/填充正常
STEP commit_probe ret=-4    Commit 返回 NOT_SUPPORT
（随后 CreateLayer 仍 SIGSEGV，exit 139）
```

而 composer VDI 的 `COMMIT_BEGIN` Trace **没有出现**，说明这个 `-4` 是 HDI impl 在客户端侧直接返回的，
调用根本没有到达 VDI——**独立进程里的 composer HDI 客户端没有连上任何服务端**（服务只存在于 RS 进程内）。

## 2. 完整因果链（已用实验逐段证实）

```text
[SAMgr 权限门]        ✅ 已绕过（NOP 分支）
[RS 接口码校验]       ✅ 已放行，token + screenId=0 拿到
[客户端→RS 建层]      ✅ CreateNodeAndSurface / CreateSurfaceAsProducer / CreateSurfaceAsConsumer 均执行
[RS 建出 producer]    ✅ 客户端拿到 ProducerSurface
[客户端申请 buffer]   ❌ RequestBuffer 挂起或 4 字节错误；buffer VDI 的 AllocMem 从未被调用
[RS 合成循环]         ❌ 从未注册 vblank，从未调用 CreateLayer/SetLayerBuffer/Commit（无 vsync 节拍）
[composer 提交]       ❌ VDI 的 Commit 依赖 DRM master，而 SET_MASTER 返回 EINVAL
[独立进程驱动 composer]❌ HDI 客户端拿不到服务（服务在 RS 进程内），Return -4 或崩溃
[厂商 VDI 直用]       ❌ 2.5MB 真机 VDI 缺 libgralloc_priv.z.so，iface=0
[直连 KMS]            ❌ DRM master 不可得；fb0 被 SELinux 拒绝
```

## 3. 结论

在既有约束下（不刷写/不重启/不改分区/不改宿主 SELinux/不杀宿主 samgr+composer），
要让“真实 HarmonyOS 7 组件渲染的界面出现在 DBY 物理面板”，**必须补齐两块本机不存在的东西**：

1. **VSync 服务**：RS 的合成循环靠 vsync 驱动，本实验室里 `CreateVSyncConnection` 是桩、
   vblank 回调也没人注册，所以 RS 永远不出帧；
2. **可用的厂商显示提交后端**：DBY 的厂商显示栈是 QTI AIDL HWC，而 H7 的 composer VDI/HDI 期待的是
   Huawei 自己的 HWC 接口；两者之间需要一个完整桥接（项目历史上的 composer wrapper 只做到了枚举）。

这两项都不是“调试”，而是需要重写缺失的系统服务；即使补齐，DRM master 也已被 Android composer 独占
（`SET_MASTER` 返回 EINVAL），仍需绕到厂商 HWC 才能真上屏。

## 4. 本轮之后的状态

- 设备：零刷写零重启；宿主 samgr(942)/composer(1194) 存活；`getprop sys.boot_completed=1`。
- 所有实验库/探针均已回滚或标注；实验室保持可用状态。
- 面板无 H7 画面，触摸未开始。
- 结论：**在当前环境与约束下，目标的“面板显示”一半无法达成**；连续第 23、24、25、26 轮受阻于同一条件。