> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 显示链路第十三轮：缓冲区不是瓶颈（RS 根本没申请）

生成时间：2026-11-22 04:10（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND12-20261122.md](H7-DISPLAY-ROUND12-20261122.md)
本轮结论：**实验室里 DRM 完全可用（我此前的 EACCES 是自己 openat 写错）**，且给 buffer VDI 加了探针后确认——
**RenderService 从头到尾没有调用过 `AllocMem`**，缓冲区不是瓶颈；瓶颈在服务端没有为我们的节点建层。

---

## 1. DRM 在 lab 内可用（重要更正）

自写静态探针 `work/h7_drm_probe.c`（纯 syscall）在 lab 命名空间/ chroot 内运行：

```text
DRM_OPEN 0x3
DUMB_CREATE 0x0            (成功)
DUMB_HANDLE 0x1
DUMB_PITCH 0x1900          (6400 = 1600*4)
DUMB_SIZE 0xfa0000         (16 MB = 1600*2560*4)
DUMB_MAP 0x0
DUMB_OFFSET 0x100000000
PRIME_TO_FD 0x0            (dma-buf 导出成功)
PRIME_FD 0x4
PRIME_MMAP 0xfffffffffffffff3   (EACCES：对 dma-buf fd 直接 mmap 被拒)
```

上一轮“DRM 不可用”是**我的探针 bug**（arm64 没有 `open`，我把 56 当 open 用，实际是 `openat`，参数错位得到 EFAULT）。
修正为 `openat(AT_FDCWD, ...)` 后一切正常。**host 侧 su 上下文**仍然开不了 card0（SELinux），但 lab 内可以。

## 2. buffer VDI 修正

`buffer_vdi_dby.cpp` 原来用 `mmap(dma-buf fd)`，在 DBY 上返回 EACCES。改为：

```text
CREATE_DUMB -> MAP_DUMB(取 offset) -> mmap(card0, offset)   // CPU 可写
PRIME_HANDLE_TO_FD                                          // 仅用于共享给 composer
```

重编后 `libdisplay_buffer_vdi_impl.z.so` SHA `909486ea…`，ABI 校验 PASS，已部署为 `/data/local/tmp/h7-dby-buffer-vdi.so`。

## 3. 决定性结论：RS 从未调用 AllocMem

在 `AllocMem` 入口加一行 stderr 标记 `VDI_ALLOC_CALLED`（SHA `731ecd59…`），跑完整轮：

```text
VDI_ALLOC_CALLED 命中: 0
CONNECT_PROBE_EXIT=16 (frame=0)
```

即：**RenderService 根本没有为我们的 surface node 申请过缓冲区**。结合 `RequestFrame` 的 `+0x40` 恒为 0，
可以确定瓶颈在服务端“没有建出这个 layer/生产者”，而不是“建了但分配失败”。

---

## 4. 下一轮

1. 服务端断点：在 `librender_service.z.so` 的 `RSRenderServiceStub` 处理创建节点的路径（或
   `RSSurfaceRenderNode` 构造处）下断点，确认客户端的 create/attach 命令是否到达、是否被应用；
2. 若没到达：检查客户端命令是否真的进了隐式事务并被 flush（`RSUIDirector::SendMessages` 是否足够）；
3. 若到达但没建层：检查 attach 的 screenId/display node 关系，或节点类型（SELF_DRAWING_WINDOW_NODE）在
   当前 RS 版本下的语义。

## 5. 状态

- 设备：零刷写零重启；宿主 samgr(942)/composer(1194) 存活。
- 实验室：buffer VDI 已更新（带标记版），`h7-rs-connect-linked-probe` 仍为自研帧探针。
- 面板无 H7 画面，触摸未开始。