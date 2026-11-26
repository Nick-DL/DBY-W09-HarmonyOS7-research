> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 原版 mapper 本地分配链实机验证（2026-11-22）

## 新结论

在 DBY-W09 当前原系统正常开机状态下，不重启，已通过真实 WKI `libsurface.z.so` 的公开 `OH_NativeBuffer_Alloc/GetBufferHandle/Unreference` 接口完成本地分配和释放：

- 64×64，RGBA8888=12，usage=0x10b：fd 有效，stride=256，size=16384。
- 1600×2560，同格式和 usage：fd 有效，stride=6400，size=16384000。
- 未知格式 0x7fffffff、protected usage=0x90b：均返回空，符合当前 DBY 线性普通内存能力边界。
- 四项矩阵 failures=0，进程退出 0；原始记录 `work/buffer-chain-audit-20261122/built.passthrough.trace.log`。

这不是 H7 系统页或渲染帧成功，仅证明应用侧真实 H7 NativeBuffer → 原版 mapper → DBY buffer VDI → MSM DRM dumb/PRIME 的分配链已经工作。RS ProducerSurface 请求和后续渲染另行验证。

## 堵点定位

原版 `libdisplay_buffer_hdi_impl_v1_4.z.so` 的 `Get()` 先尝试远端 allocator，再取得本地 IMapper1.3 和 IMetadata1.1。即使远端 allocator 缺失，本地 mapper 仍可完成可支持的分配。原版 `AllocMem` 调 mapper 的 `IsSupportAllocPassthrough`，成功则进 `AllocMemPassThrough`。

原版 mapper 通过 dlopen basename `libdisplay_buffer_vdi_impl.z.so` 加载 VDI。当前隔离根缺 mapper，且自有 `buffer_vdi_dby.cpp` 的 `IsSupportAllocPassthrough` 固定返回 -2，导致本来可由 DBY 分配的请求转向缺失的远端 allocator。不能以旧的 AllocMem 未命中就断言必须先移植完整 HDF 内核或重写全部服务。

从已校验的 WKI vendor ext4 夹具用现有 7-Zip 提取原版 mapper1.0/1.2/1.3 及 metadata1.1，未修改其代码。LD_LIBRARY_PATH 明确包含 `/vendor/lib64/passthrough:/vendor/lib64:/lib64`；原始库加载跟踪见 `mapper.libraries.trace.log`。

## 两层验证，严格区分

1. 定位用二进制夹具：仅在 `vendor-local` 的自有 VDI 副本，将自身 `IsSupportAllocPassthrough` 的 `mov w0,#-2` 改成 `mov w0,wzr`。具体偏移、前后字节和 hash 见 `local-allocation-fixture.json`。这只用于证明路径，不宣称其无条件返回成功适合部署。`local.passthrough.trace.log` 中 64×64 申请/释放成功。
2. 正式源码实现：`work/graphics-vdi/prototype/src/buffer_vdi_dby.cpp` 加 `SupportsLocalAlloc`，对已知线性 RGB 格式、1..4096 尺寸、普通 CPU/DMA/显示/GPU usage、expectedSize=0 返回本地支持；拒绝 protected、未知/vendor usage、未知格式。AllocMem 使用同一检查。原源码副本已存审计目录。通过 WSL Clang21 真实构建，未依赖二进制补丁，完成上述四项实机验证。

正式 VDI：`work/graphics-vdi/prototype/build-local-20261122/libdisplay_buffer_vdi_impl.z.so`
SHA256 `d6e48c0ce2e015b825b2a0cc5dd71e77d131c89a2368ce7cbb64479a22ac1a17`。

矩阵探针：`work/buffer-chain-audit-20261122/native_buffer_matrix`
SHA256 `57e4666d36dcc9c3ffafb59c7d7be885bc3a69495fd165516f9801b64cbf702b`。

构建入口：`build_local_buffer.sh`。运行入口：`run_buffer_matrix.sh built`，通过既有 `h7-private-mount-exec` 创建私有挂载环境。

## 实验修正和边界

- 第一组隔离根的 `/dev/urandom` 是空普通文件，导致 donor libc++ random_device EOF。绑定真实 `/dev/null,zero,random,urandom` 后复测，不能把此前 abort 当作 mapper/allocator 问题。
- syscall tracer 的独立副本仅把原有字符串过滤器 `graphic_config` 改为 `.so` 用于记录库加载；原 tracer 不变，目标库代码不变。副本 SHA256 `e3a5fb8dec281998b551033f724b7d35a710759e58a864d553e8520f3c968d9b`。
- 使用当前已存在 `/dev/binderfs/h7-lab-token-20261121-2`，设备号 `1e4:6`。没有新建、卸载或销毁 BinderFS。
- 没有设备重启、分区写入或接管宿主显示；宿主 samgr PID942、QTI composer PID1194 在实验后均仍在。
- buffer VDI 的跨进程 Mmap/导入、缓存维护、元数据等并未因本轮自动完善。当前验证限定在进程本地 passthrough，后续 RS/consumer 的 fd 传递和映射仍需独立实测。

## WSL 状态更正

沙箱内 `wsl --list/--status/--version` 返回 Windows“指定的登录会话不存在。可能已被终止。”、exit=0xffffffff。改用获准的沙箱外执行后全部正常，Ubuntu 正在运行，WSL3.0.5.0、Linux6.18.58.1、Clang21.1.8 可用。不是发行版损坏，不需要重启/重装。此前“WSL 无法启动”的描述已向用户更正。

在确认此点前曾在项目内下载并验证 Zig0.15.2 便携工具链，并成功另行编译 VDI；随后正式验证使用恢复可用的原 WSL Clang。Zig 官方 zip SHA256 `3a0ed1e8799a2f8ce2a6e6290a9ff22e6906f8227865911fb7ddedc3cc14cb0c`，仅存项目 D 盘。

## 后续

保持“选项1补齐最小服务链、选项2承担实机上屏”主线。先将 mapper 和正式 VDI 接回已存在的 RS 实验。旧 RS 探针 BufferRequestConfig 的 format=3 与本轮已验证的 WKI RGBA=12 不符，独立新探针改为12、strideAlignment=8、usage=0x10b，直接观测 ProducerSurface::RequestBuffer，避免旧探针原地重构 GL 对象干扰。

再根据真实返回/等待位置定位 Surface 生产者、VSync 和跨进程 consumer。取得连续真实 H7 缓冲区之后合并 recovery 上屏、系统页依赖和触屏验证；当前不能声称已有可交互界面。


## RS ProducerSurface 后续实测：RequestBuffer 已成功返回

未加本地策略的对照：SA10_READY=1、RenderService 存活；客户端完成 token、director、display/node、attach、事务提交，取得 ProducerSurface。RequestBuffer 进入 Binder 后25秒未返回，服务端日志持续 allocator_proxy 发现尝试。记录：`rs-buffer-run.out`、`rs-render-permission-client.log`、`rs-render-permission-run.log`、`rs-hilog.log`。

为检验缺失的可选远端服务是否拖延本地分配，构建独立源码兼容层 `libh7_buffer_local_policy.so`：只在本轮 RS/客户端子进程中预加载，拦截 IAllocator V1_0/V1_4::Get(false) 立即返回空 sptr，明确表达该隔离根没有远端 allocator。仍保留 donor IDisplayBuffer::Get 自身501次10毫秒重试和随后 mapper 选择；Get(true) 转发原函数。不改原始 HDI 库，不替代 mapper、SurfaceBuffer、Binder、RS 或实际分配。

启动器 `buffer_chain_launcher` 在 H7 子进程内设 LD_PRELOAD 后 exec 目标，避免影响 Android 宿主工具。返回结构按 donor 调用现场的 x8 sret ABI 编译并核对。源码、构建与运行入口均在审计目录。

加策略后，真实 RS ProducerSurface::RequestBuffer **返回0**，`hb=7898d07380`、`fence=7898c7ea80` 均非空。客户端退出0；RS 在客户端结束后仍存活，最终由既定65秒超时结束。服务端有 VDI_ALLOC_CALLED；两侧均有策略命中记录。没有伪造请求成功或替代 H7 SurfaceBuffer。

证据：`rs-policy-run.out`、`rs-policy-render-permission-client.log`、`rs-policy-render-permission-run.log`、`rs-policy-hilog.log`。

SHA256：策略库 `bddbd61e761d8112f1c3f04d1f190c22d84efc8e356b960737c40480eb0e980b`；启动器 `0259a019f7497c12a58ecad141aa4a8089eecd316f813154d5acee06223d51b5`；RS 探针 `a9e72316d50cb4635676ab3ec30e69f66d80885df88edc737f3e20f136ab0685`。

结束后节点恢复 `1e4:6 root:root 0600`；宿主 samgr942 / composer1194 均在，实验进程退出，无重启。

下一边界是客户端句柄/跨进程映射、NativeWindow/Surface FlushBuffer→消费回调，以及 VSync/合成提交。当前 VDI Mmap 只返回 handle.virAddr，应先观测真实传回句柄与公开 Map 返回，不能据分配成功认定跨进程映射已完善。尚无 RS 渲染帧、系统页或实体触摸验收。

后续探针优先用 H7 公开 NativeWindow 接口，参数依据华为[官方 NativeWindow 文档](https://developer.huawei.com/consumer/en/doc/harmonyos-references/capi-external-window-h/)并与本地 WKI 原始二进制复核，避免旧探针原地构造 GL 对象带来的 ABI 干扰。
