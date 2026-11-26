> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 显示链路第三轮：dict 日志可读化（首次成功）

生成时间：2026-11-22 01:30（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND2-20261122.md](H7-DISPLAY-ROUND2-20261122.md)
本轮结论：**H7 的 dict 式日志第一次被读出正文**（`H7DICT` 前缀，共 126 条），证明此前“看不到报错”是缺 hilogd，而不是没有日志。面板仍无 H7 画面。

---

## 1. 关键突破：dict 日志可读

做法：把 `$ROOT/lib64/libhilog.so` 整体换成本实验室自制的同名库
`work/libhilog_trace.c` → `work/libhilog_trace.so`（SHA `3e7d617e…`），导出与原库同名的一整套符号：
`HiLogPrintDictNew / HiLogPrintComm / HiLogPrintDict / HiLogPrintNoDict / HiLogPrint / HiLogPrintArgs /
HiLogIsLoggable / HiLog::Debug|Info|Warn|Error|Fatal / 各 HiLog* 辅助`。
dict 几条按观察到的调用约定（x3=文件名、x6=格式化字符串）打印，其余为惰性桩。

第一次跑出了可读日志（`h7-anim-trace-20261122/clean-client.log`）：

```text
H7DICT BootAnimation: main enter
H7DICT BootAnimation: BootAnimationController START
H7DICT BootAnimation: parse config json error, create default config
H7DICT BootAnimation: BootCompatibleDisplayStrategy START
H7DICT BootAnimation: GetConnectToRenderMap start waiting for %{public}d screens with 10s timeout.
H7DICT BootAnimation: BootAnimationStrategy::%{public}s Screen connected:%{public}lu
H7DICT BootAnimation: GetConnectToRenderMap wait finished normally. Currently got %{public}zu.
H7DICT BootAnimation: GetConnectToRenderMap %{public}s set screen change callback end.
```

同轮还看到 `imageUtils: [ImageUtil]failed to register plugin server`、`PluginServer: failed to find any valid plugin path`
——图片解码插件缺失，这对 bootpic 图片序列路径是硬伤，后续要评估。

**注意**：这一轮 bootanimation 在该行之后 **SIGSEGV**（`BOOTANIMATION_EXIT=139`，pc 落在
`/lib/ld-musl-aarch64.so.1`），所以那之后没有更多日志。崩溃极可能是自制 libhilog 缺符号/签名不全导致，
需要改成“转发 + 打印”的完整实现再判断。

---

## 2. 本轮踩到的坑（都已记录，避免重复）

1. **动画进程必须带 `LD_LIBRARY_PATH=/animation-probe:/lib64:/vendor/lib64`**，否则
   `librender_service_client.z.so` 等找不到，`execve` 直接 127。本轮一度把这一行改掉，导致连续几轮 127，已恢复。
2. **LD_PRELOAD 不能放在宿主侧**：`LD_PRELOAD=... timeout ... chroot ...` 会让宿主 toybox 的 `timeout`
   去加载 `/lib64/libhilog_dicttrace.so` 而失败。为此写了静态启动器 `work/h7_exec_preload.c`（在 chroot 内
   设置环境变量再 exec），但它当前还有 bug（附带的几次运行为 127），暂不作为主线。
3. **输出位置**：动画进程的 stderr 写到 `$ROOT/render-permission-client.log`，不是 `run.out`；
   之前几轮“没有 dict 输出”的判断错误就来自这里。
4. **`unshare` 的 EPERM 窗口**可以持续数分钟，脚本内重试不够；改为宿主侧重试（每次新 su 会话）更可靠，
   capture 脚本也已改成 `-m -n -p` 失败后回退 `-m`。

---

## 3. 本轮基线复核（`h7-anim-r3-final-20261122/`）

```text
SA10_READY=0（本轮采样时未在窗口内看到 insert SA:10，属采样时序）
bootevent.bootanimation.started / finished 均置位
BOOTANIMATION_EXIT=124（进程存活到 20s 超时）
composer: INIT / REG_HOTPLUG / HOTPLUG_REGISTERED / HOTPLUG_REPLAY（本轮未到 MODES）
```

链路仍可跑通，但采样时序有波动，判定轮次时要同时看 `SA10_READY` 与 composer trace。

---

## 4. 下一轮计划

1. **把 libhilog 替身做成“转发 + 打印”**：dict 两条打印后仍调用原实现（通过 `dlopen("/lib64/libhilog_inner.so")`
   + `dlsym`），其余符号转调 inner，避免缺符号导致的 SIGSEGV。
2. 用它重跑动画，看 `set screen change callback end` 之后到底走到哪一步
   （`InitRsDisplayNode` / `InitRsSurfaceNode` / `PlayPicture` / `RequestFrame`）。
3. 针对 `ImageUtil plugin server` 缺失：确认 bootpic 解码是否必须该插件；必要时换用能解码的路径
   （例如改用 `RSSurface::RequestFrame` + 自绘，不依赖图片解码）。
4. 拿到首帧后立刻做 composer `ADDFB/PRESENT` 证据与真机拍照，再进触摸。

---

## 5. 新增文件

| 文件 | 说明 |
|---|---|
| `work/libhilog_trace.c` / `work/build_hilog_trace.sh` | 整库替换式 libhilog（首次读出 dict 正文） |
| `work/libhilog_dicttrace.c` / `work/build_hilog_dicttrace.sh` | 仅 2 个符号的 preload 版（供后续验证） |
| `work/h7_exec_preload.c` / `work/build_h7_exec_preload.sh` | chroot 内设置环境变量的静态启动器（待修） |

哈希：`libhilog_trace.so` = `3e7d617e75decd3c9174bf7ceb74c72148a047ae38e96c496a52b3126506a184`；
`h7_exec_preload` = `83978434eec17a0d6e384cf820841317a5da25040b8492168530d50015eff0b0`。