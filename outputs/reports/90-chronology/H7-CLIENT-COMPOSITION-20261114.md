> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# 真 H7 界面：单一合成缓冲区路线

11 月 7 日已有 H7 用户空间通过 Mesa/KGSL 在 FD650 离屏绘制并读回像素的实机证据，见 `outputs/wki-donor-audit/gpu-offscreen-findings.md`。优先复用这条 GPU 路径。11 月 14 日的交接报告确认 RenderService 可初始化，随后卡在 composer 服务发现。显示服务的注册与合成缓冲区的交接目前比完整 init 启动更直接影响首帧。

原 DBY composer 原型没有请求客户端合成，也没有报告图层的合成类型变更。Commit 优先选最上层缓冲区，失败时还能用彩条返回成功。这无法验证多层系统界面。本轮修改 `work/graphics-vdi/prototype/src/composer_dby.cpp`，请求客户端合成并报告所有有效图层，Commit 只尝试显示客户端合成目标，只有成功设置 CRTC 才返回成功。单独的 DRM selftest 仍保留。客户端类型值 0 取自本地 H6 参考头，H7 运行时 ABI 仍需确认。VBlank 回调仍是 Commit 后产生的软件事件，时间戳改用单调时钟。

WSL 构建及 ELF 检查通过。81 个目标导出和 54 个服务候选符号全部覆盖。composer SHA256 `5f4a76b1adb2a799fe94342be4dbf6fa04f060124c58966e973bd30f82e65705`。覆盖报告只验证符号存在。仍需实测 H7 端函数签名、缓冲区格式与 stride、FD 所有权、acquire fence、DRM 对象回收和持续 VSync。

下一步以真实 RenderService 第一次提交含可识别 H7 内容的合成目标为门槛。先离线确认 donor composer 的注册路径和实际调用 ABI，确认现有 VDI 能被调用。随后验证 Mesa native-window 与 allocator 缓冲区的互操作，再验证面板输出和一次触摸导致 H7 界面状态变化。此次未启动 h7lab。它仍会新建 binderfs，交接报告的若干成功轮次没有解释本机已确认的 binderfs 清理 panic，实验前须厘清这个差异。未执行真机刷写或重启。
