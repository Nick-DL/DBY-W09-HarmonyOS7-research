> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 显示链路第五轮：自研客户端拿到 RenderService 会话

生成时间：2026-11-22 01:55（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND4-20261122.md](H7-DISPLAY-ROUND4-20261122.md)
本轮结论：**自研 H7 客户端第一次在实验室里跑通了自己的会话建立链路**（connect token → RSUIDirector →
RSUIContext 全部非空），停在 `RSSurfaceNode::Create` 内部（SIGSEGV，pc 在 ld-musl）。面板仍无画面。

---

## 1. 自研客户端与进度

新增：`work/h7_rs_frame_probe.cpp`（`work/build_h7_rs_frame_probe.sh` 构建），按 BootAnimation 的
ABI 逐级建链，每一步都打印，便于 fail-stop 定位：

```text
STEP interfaces=0x7d88ebfef8        RSInterfaces::GetInstance()
STEP token=7d91876080 0             RSInterfaces::GetConnectToRenderToken(0)
STEP director=7d91942a40 ...        RSUIDirector::Create(sptr, shared_ptr<RSUIContext>)
STEP ui_context=0x7d9186b400 ...    RSUIDirector::GetRSUIContext()
<crash>                             RSSurfaceNode::Create(...)
CONNECT_PROBE_EXIT=139
```

即：**会话与 UI 上下文都拿到了**，这是本项目第一次由自研客户端（不是 BootAnimation）建立 RS 会话。

### 关键 ABI 修正（本轮踩到并解决）

`RSUIDirector::Create(sptr<IRemoteObject>, shared_ptr<RSUIContext>)` 的 **sptr 也是按引用传递**
（bootanimation `0x18680..0x18690`）：

```text
x0 = &sptr<IRemoteObject>     （不是 sptr 的值！）
x1 = &shared_ptr<RSUIContext>
x8 = &sret（shared_ptr<RSUIDirector>）
```

第一版按值传 sptr，直接 SIGSEGV；改为传地址后 director/context 都正常返回。

---

## 2. 当前卡点：`RSSurfaceNode::Create` 崩溃

- 现象：调用后 SIGSEGV，`FAULT_CALLER pc` 落在 `/lib/ld-musl-aarch64.so.1`，返回地址在
  `/animation-probe/librender_service_client.z.so`；与之前 BootAnimation 在
  “set screen change callback end” 后崩溃的形态**完全一致**。
- 这种“pc 在动态链接器、lr 在业务库”的形态通常意味着 **懒绑定失败**（某个未解析符号在解析路径上出错）。
- 本轮已排查并补齐：`librender_service_client.z.so` 的 1510 个 UND 符号里，只有 8 个在实验室 237 个库中找不到，
  其中 5 个是 `Rosen::FrameCollector/FramePainter`，另有 `__register_frame_info/__deregister_frame_info/__at_fini`。
  已构造 `work/libframe_stub.c`（`libframe_stub.so`）提供这些空实现并链接进探针（已确认被加载），
  **但仍然崩溃** → 说明还有别的解析/ABI 问题，需要下一轮用断点或符号化进一步定位。

---

## 3. 附带确认

- `librender_service_client.z.so` **没有** `RSSurface::RequestFrame/FlushFrame` 导出符号，它们在虚表
  （`RequestFrame`=+0x20，`FlushFrame`=+0x28，`GetCanvas`=+0x30），探针已按此实现调用（尚未执行到）。
- 设备侧暂存文件 `h7-rs-connect-linked-probe` 已还原为原探针；新探针保留在 `/data/local/tmp/h7-rs-frame-probe`。

---

## 4. 下一轮计划

1. 用 ptrace 断点在 `RSSurfaceNode::Create` 内部（或 PLT 解析点）定位到底哪个符号/参数导致崩溃；
   也可对比 BootAnimation 调用时的完整栈布局（它的 `RSSurfaceNodeConfig` 结构与我们的差异）。
2. 如果 `RSSurfaceNode::Create` 的 config 结构在新版本更大/不同，改为**完全复刻 BootAnimation 的构造顺序**
   （逐字段 memset + 字符串 assign + isSync 位置）。
3. 打通后依次拿到 `AttachToDisplay(0)` → `ExtractRSSurface` → `RequestFrame` → `FlushFrame`，
   目标是 DBY composer 出现 `ADDFB/PRESENT`。
4. 首帧上屏后立即拍照留证，再做触摸闭环。

---

## 5. 证据

| 文件 | 说明 |
|---|---|
| `h7-frame-probe-1/2/3-20261122/` | 三轮探针运行（token 失败→ABI 修正→context 成功、Create 崩溃） |
| `work/h7_rs_frame_probe.cpp` | 探针源码（含每一步 STEP 打印） |
| `work/libframe_stub.c` | 5+3 个缺失符号的空实现 |
| `work/h7_rs_frame_probe` | SHA `ee68fdf5…`（带 stub） |
| `work/libframe_stub.so` | SHA `ba2f0795…` |