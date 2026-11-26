> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 显示链路第七轮：命名空间问题定位 + RequestFrame 确认

生成时间：2026-11-22 03:05（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND6-20261122.md](H7-DISPLAY-ROUND6-20261122.md)
本轮结论：**找到并绕过了“跑一轮就再也 unshare 失败”的根因（是 `-n`/`-p` 命名空间，不是全部 unshare）**；
自研客户端链路稳定推进到 `RequestFrame`，并确认调用的就是 `RSSurfaceOhosGl::RequestFrame`（ABI 正确），
但它返回空帧。面板仍无画面。

---

## 1. 环境问题定位（本轮最大收益）

之前“每次成功运行后 `unshare` 失败十几分钟”的现象，实测分辨出：

```text
unshare -m      -f helper sh script   -> 成功（rc=0，脚本正常跑完）
unshare -m -n -p -f helper sh script  -> "unshare: Operation not permitted"
```

即**挂载命名空间可用，网络/PID 命名空间不可用**。此前 capture 脚本先试 `-m -n -p`，失败后才回退 `-m`，
而回退分支又被前面的失败状态干扰，导致大量“跑空”。

处理：

- `capture_live_samgr_get.sh` 的尝试顺序改为 **先 `-m`**；
- 新增 `work/run_phase_foreground.sh`：在前台命名空间内启 sink + 跑 runner，
  配合 `su -c "unshare -m -f helper sh run_phase_foreground.sh <phase>"` 使用，稳定成功；
- 新增 `work/run_lab_phase.ps1`（宿主侧重试驱动）与 `work/list_lab_procs.sh`（确认无残留进程/挂载）。

副作用：没有 PID 命名空间后，H7 进程与宿主共享 PID 空间，但 binder 仍是实验室自己的
`h7-lab-token-20261121-2`，隔离性不受影响；`.priv` 里所有 `ps` 过滤已按 cmdline 处理。

---

## 2. 自研客户端进度（`h7-frame-probe-12-20261122/`）

```text
STEP interfaces=0x798d5ffef8
STEP token=7992676e00 0
STEP director=7992743c40 79927eec80
STEP ui_context=799266a980 79927eee20
STEP node=7992650600 79927eedc0
STEP bounds=done
STEP attach=done
STEP send_messages=done
STEP surface=0x7992640718 ctrl=7992640700
STEP vtable=798ae8ab20 request=798ae0e0c4 flush=798ae0e4f4
STEP frame=0 ctrl=0
```

- 虚表槽位已用符号核实：`vtable[4]` = `RSSurfaceOhosGl::RequestFrame(int,int,uint64_t,bool,bool)`
  （`librender_service_base.z.so` `0x8ce0c4`），`vtable[5]` = `RSSurfaceOhosGl::FlushFrame(unique_ptr&,uint64_t)`（`0x8ce4f4`）。
  之前误以为是 `GetCanvas`，是把映射的 file offset 算错 0x1000 导致的，已更正。
- 调用参数与 BootAnimation 一致：`(w1=1600, w2=2560, x3=0, w4=1, w5=0, x8=&out)`。
- 结果 `frame=0`：RequestFrame 内部没有拿到 buffer/frame。

### 下一步查 RequestFrame 内部失败点

1. 反汇编 `0x8ce0c4`（936 字节）看它的失败分支与日志字符串（dict 格式，需要替换库或读 fmt 表）；
2. 更直接：在 `RSSurfaceOhosGl::RequestFrame` 入口/返回处下断点，看它是否调用了
   `CreateSurfaceBuffer`/`RequestBuffer` 以及返回值；
3. 也可能是 **surface producer 尚未建立**：需要确认服务端 `RSSurfaceRenderNode` 是否真的创建
   （可在 RenderService 侧对 `CreateNodeAndSurface` 下断点，或用替换版 libhilog 读 dict 日志）。

---

## 3. 状态

- 设备：零刷写零重启；宿主 samgr(942)/composer(1194) 存活；无残留实验进程（已用 `list_lab_procs.sh` 确认）。
- 实验室：`h7-rs-connect-linked-probe` 指向自研探针（SHA `cae3e91f…`）。
- 面板无 H7 画面，触摸未开始。

## 4. 下一轮

1. 用 `-m` 命名空间 + 前台 runner 稳定跑轮次（环境问题已解除）；
2. 定位 `RequestFrame` 返回空的原因（断点或读日志），必要时改用 `RSSurfaceNode::GetSurface()` +
   `Surface::RequestBuffer` 的原生路径；
3. 一旦拿到帧，按 `FlushFrame(unique_ptr&, uint64) × vtable[5]` 提交（注意第二个参数是 unique_ptr 的引用，
   需要构造 `unique_ptr<RSSurfaceFrame>`），目标 composer `ADDFB/PRESENT` + 真机画面。