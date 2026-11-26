> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 显示链路第六轮：surface node 与 RSSurface 打通，卡在 RequestFrame

生成时间：2026-11-22 02:40（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND5-20261122.md](H7-DISPLAY-ROUND5-20261122.md)
本轮结论：自研客户端把链路推进到 **`RSSurfaceNode::Create` → `AttachToDisplay(0)` → `ExtractRSSurface`
全部成功**，拿到非空 `RSSurface` 并读出其虚表；`RequestFrame` 仍返回空帧。面板仍无画面。

---

## 1. 本轮解决的两个 ABI 问题

### 1.1 `RSSurfaceNode::Create` 崩溃 = libc++ 空字符串布局写错

上一轮在 Create 内部 SIGSEGV。根因是 config 里的 `std::string SurfaceNodeName` 被我们写成
`config[0] = 0x01`。libc++ 短字符串的**首字节最低位是 long 模式标志**：`0x01` 表示 long 模式，
于是库把后面的 8 字节当 size、把再后面 8 字节当 data 指针（为 0），一读就崩。

改为全零（短模式、size 0）后：

```text
STEP node=75f6e52a00 75f6fee9e0     <- 非空
STEP attach=done
```

### 1.2 `RSSurfaceExtractor::ExtractRSSurface` 是 sret 返回

反汇编（`0x2679f0`）显示它把结果写进 **x8 指向的 16 字节**（`stp x10,x8,[x19]`，取自 node 的
`+0x408/+0x410`）。按普通返回值（x0）调用必然崩。改为 `x8=&out` 的蹦床后：

```text
STEP surface=0x75f6e40018 ctrl=0x75f6e40000
STEP vtable=0x75ee70ab20 request=0x75ee68e0c4 flush=0x75ee68e4f4
```

虚表内容与上一轮反汇编推断的槽位一致（request=+0x20、flush=+0x28）。

---

## 2. 当前卡点：`RequestFrame` 返回空

已按 BootAnimation 的调用约定执行：

```text
CallRequestFrame(surface, 1600, 2560, &out, vtable[4])
   -> x0=surface, w1=1600, w2=2560, x3=0, w4=1, w5=0, x8=&out, br vtable[4]
```

结果 `frame=0`。已补充的动作：

- `RSUIDirector::SendMessages()` 提交事务（否则服务端可能还没建立节点/生产者）；
- `RSNode::SetBounds/SetFrame(0,0,1600,2560)`、`SetBackgroundColor(0xFF000000)`（与 BootAnimation 对齐）；
- 调用前 `usleep(300ms)` 等服务端处理。

注：带 bounds 的这版因 `unshare` 窗口未打开而没有实际跑完（见第 4 节），`frame=0` 的结论来自
未设 bounds 的上一版；下一轮先补跑这一版。

---

## 3. 可能原因（下一轮验证顺序）

1. **服务端还没建立 surface producer**：需要确认 `AttachToDisplay` 后服务端是否真的创建了
   `RSSurfaceRenderNode`（可看 RenderService 的 dict 日志，或对 `RSRenderServiceStub::CreateNode` 下断点）。
2. **buffer 申请链路不通**：RequestFrame 内部要向 HDI/allocator 申请 buffer，实验室缺 HDF `dev_mgr`
   的历史问题可能就在这里发作；需要看 DBY buffer VDI 是否被调用。
3. **调用参数不完整**：RequestFrame 可能还要求先 `SetFrameGravity`/`SetPositionZ` 等；下一步直接复刻
   BootAnimation 的完整初始化顺序（SetRotation、SetPositionZ、SetFrameGravity、SetBootAnimation）。

---

## 4. 运行环境问题（影响效率，必须记录）

- **每次成功运行后，`unshare` 会失败数分钟到十几分钟**（`-m`、`-m -n -p` 都一样），期间 capture 脚本
  的重试全部失败；换一个**新的 su 会话**有时能立刻成功。推测与上一轮挂载命名空间回收有关，尚未定位。
- 因此本轮多次“跑空”（`run.out` 只有 33 字节 `unshare: Operation not permitted`），
  判定一次实验是否有效必须先看 `run.out` 第一行，而不是看 client 日志（client 日志可能是上一轮的残留）。
- 采集证据一律写到 `h7-frame-probe-N-20261122/`，以 `run.out` 时间戳与 `STEP` 行判断新鲜度。

---

## 5. 状态

- 设备：零刷写零重启；宿主 samgr(942)/composer(1194) 存活。
- 实验室：`h7-rs-connect-linked-probe` 当前指向自研探针（SHA `cae3e91f…`），原探针备份在
  `/data/local/tmp/h7-rs-connect-linked-probe.orig`。
- 面板仍无 H7 画面，触摸未开始。

## 6. 下一轮

1. 先补跑带 bounds 的版本，确认 `frame` 是否仍为空；
2. 若仍空，对 RenderService 侧 `CreateNode/CreateNodeAndSurface` 路径下断点或用 dict 日志确认服务端是否建节点；
3. 继续复刻 BootAnimation 的完整初始化顺序，直到 `RequestFrame` 返回非空帧；
4. 拿到帧后按 vtable[+0x28] FlushFrame，目标 composer `ADDFB/PRESENT` + 真机画面。