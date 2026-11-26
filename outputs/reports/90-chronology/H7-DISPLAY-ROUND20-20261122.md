> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 显示链路第二十轮：中期评估——生产者/消费者都已创建，缓冲区申请链路仍断

生成时间：2026-11-22 06:20（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
起点报告：[H7-THREE-CONVERSATION-RESEARCH-REPORT-20261121.md](../20-reviews/H7-THREE-CONVERSATION-RESEARCH-REPORT-20261121.md)
本轮结论：服务端**生产者与消费者都确实被创建**（死循环旁证）；但 `AllocMem` 仍未被执行，
buffer 申请卡在更上一层；同时确认 **DRM master 拿不到**（`SET_MASTER` 返回 EINVAL），
直连 KMS 上屏不可行。

---

## 1. 本轮三个实验

### 1.1 `Surface::CreateSurfaceAsConsumer` 确实执行

把该函数入口改成 `b .`（libsurface VA `0x6bc68`），客户端在 `STEP display_sent` 后卡死（exit 124）
→ **服务端建层时消费者也被创建了**。结合上一轮的生产者证据，`Surface` 的 producer/consumer 一对都在。

### 1.2 buffer VDI 的 `AllocMem` 仍然 0 次

在 RequestBuffer 实验轮里，带标记的 buffer VDI（`VDI_ALLOC_CALLED`）**一次都没打印**
→ buffer 申请没有走到我们的 VDI 实现，而是卡在更上层（很可能是 display_buffer HDI 服务/代理，
该服务在实验室里没有运行或没有绑定到可用后端）。

### 1.3 DRM master 不可得

自写探针（纯 syscall）在 lab 内：

```text
DRM_OPEN 0x3
SET_MASTER 0xffffffffffffffea      (-22 EINVAL)
DUMB_CREATE 0x0
PRIME_TO_FD 0x0
```

`SET_MASTER` 返回 EINVAL（不是 EBUSY），说明该内核/驱动路径不支持用 legacy master ioctl 夺取主控。
因此**不能绕过 Android composer 直接 SETCRTC 上屏**，上屏只能经由现有 DBY composer。

---

## 2. 中期状态（对照目标）

| 验收项 | 状态 |
|---|---|
| H7 面板显示真实 H7 组件渲染的界面 | **未完成**（无 buffer、无上屏） |
| 至少一次实体触摸改变 H7 界面 | **未开始** |
| 同轮真机画面 + H7 渲染 + 输入证据 | **未完成** |

已打通并留有证据的环节：SAMgr 权限门绕过、RS 接口码校验放行、客户端取得 screenId=0 与 connect token、
RS 会话建立、display/surface 节点创建、attach、服务端 CreateNodeAndSurface/生产者/消费者创建。

仍未打通：**客户端拿不到可用的 buffer**（生产者存在但 buffer 申请链路没有到达我们的 VDI 实现），
以及上屏（只能经 DBY composer）。

## 3. 下一轮候选

1. 查 display_buffer HDI 服务/代理在实验室里的状态（`libdisplay_buffer_proxy_1.1.z.so` 的调用路径），
   必要时用死循环法确认它是否被调用、卡在哪一步；
2. 若该服务缺失，考虑用我们的 buffer VDI 直接实现一个本地 display_buffer 服务端，让 RS 的代理连上它；
3. 同时评估把 RS 的 layer 提交到 DBY composer 时，composer VDI 是否需要 buffer 句柄（而非 DRM master）。

## 4. 状态

- 设备：零刷写零重启；宿主 samgr(942)/composer(1194) 存活。
- 实验室：`libsurface.z.so` 已还原（SHA `012d4cfd…`），`h7-rs-connect-linked-probe` 是 DRM 探针。
- 面板无 H7 画面，触摸未开始。