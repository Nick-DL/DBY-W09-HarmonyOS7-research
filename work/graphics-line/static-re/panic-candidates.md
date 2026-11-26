# panic 触发候选（task-20 / G3 静态 RE 结论）

依据：`H7-graphics-kernel-surface.md` + `evidence/*`。约束：纯静态，未实机。
**重要背景**：DBY 内核被 H7 init 设置了 `/proc/sys/kernel/panic_on_oops=1`（H7 init.cfg 第 43 行），
所以任何内核 oops/BUG 都会表现为 AP_S_PANIC 复位；而 loglevel=0/pstore=n 导致 panic 文本不可见
（`ds87-logs/diag.txt` 的 `/proc/cmdline` 同时证明复位原因为 `reboot_reason=AP_S_PANIC sreason=SP_PC_AE`）。
因此不需要“必然 BUG 的调用”，只需要“某条路径触发内核 oops”即可解释现象。

## 候选清单（按“可解释 render_service 2–6s 复位”的可信度排序）

### C1【高，防守项】为 Maleoon/GLES 打开内核接口时使用伪节点/别名 → 私有 ioctl 落到错误驱动
- 证据：`libmaleoon_v300.so`（SONAME=`libhvgr.so`）是 H7 EGL/GLES/Vulkan 的唯一 vendor 后端；
  它打开 `/dev/hvgr0`（GPU）、`/dev/hisi_perf_ctrl`、`/dev/scene_ctrl`，并使用**非标准编码**的私有 ioctl：
  `0x40045402`、`0xc01ccc01`、`0x40505007`、`0x40087819`、`0x80044601`（见证据 §4）。
- 机制：这三个节点在 DBY 上都不存在，所以当前镜像里 libmaleoon 会在 open 阶段干净失败（H7 随后回退 Mesa）。
  **但一旦为了“让 GPU 跑起来”而 mknod 任意 minor/把它 symlink 到 `/dev/kgsl-3d0`、`/dev/dri/card0` 或某个 misc 设备**，
  这些私有 ioctl 会进入一个不懂该 ABI 的驱动：多数情况返回 -ENOTTY，但若 cmd 的 bit 恰好匹配某个驱动的 ioctl
  且把用户指针/长度按另一结构解释（或 mmap 语义错配）→ 内核内存破坏/oops → panic_on_oops=1 → AP_S_PANIC。
- 结论：**不要伪造 hvgr0/scene_ctrl/hisi_perf_ctrl，也不要给它们随便 mknod 10,x**。当前没有问题，但这是后续“GPU 兼容层”最容易踩的雷。
- 一次验证：在现有镜像里确认三节点不存在（`ls /dev | grep -E 'hvgr|scene|perf_ctrl'`），render 复位应仍发生 → 说明不是本项。

### C2【高，当前最可疑】原厂 Kirin composer/displayengine VDI 未替换时操作 DBY 真实存在的 `/dev/graphics/fb0`
- 证据：`libdisplay_composer_vdi_impl.z.so` 直接打开 `/dev/graphics/fb0`、`/sys/class/graphics/fb0/*`，使用
  `FBIOGET_VSCREENINFO`(0x4600) + 大量 Huawei DPU 私有 `'D'` ioctl + fb mmap；`/dev/graphics/fb0` 在 DBY 上是
  **真实存在的 msm_drm fbdev**（kernel log：`msm_drm ... fb0: msm frame buffer device`；H7 ueventd 会按 sysfs 创建该节点）。
- 机制：只要 render/composer 进程加载的是**原厂 VDI**（DS 镜像中 VDI 注入只 bind-mount 覆盖了
  `libdisplay_composer_vdi_impl.z.so` / `libdisplay_buffer_vdi_impl.z.so`；若某次 run 注入未生效、或 HDF passthrough
  在 render 进程内直接 dlopen 了 `/vendor/lib64/libdisplay_composer_vdi_impl.z.so` 的备份/其它路径），
  H7 就会以 Kirin panel 参数调用 `FBIOPUT_VSCREENINFO`/翻页，把 DBY 显示切到不匹配模式；
  DBY msm_drm fbdev 在模式切换/竞争（同时我们的 VDI/预置显示状态在跑）下的错误路径可触发 oops → panic。
- 一次验证：确认 render-only 镜像的 VDI bind 注入状态（preinit 日志 `vdi inject result` / `vdi_selftest status`）；
  或临时用空 stub 覆盖原厂 composer VDI 再跑，观察复位是否变化。

### C3【中高】render 进程内 HDF passthrough → 我们自研 DBY VDI 的 DRM dumb/PRIME 生命周期
- 证据：`librender_service.z.so` 通过 `libcomposer.z.so` 连接 composer 服务；HDF 客户端在没有独立
  `composer_host` 进程时存在 passthrough/in-process 加载路线的可能（`libhdf_ipc_adapter`/driver 库随 HDI 客户端在进程内加载）。
  我们的 DBY VDI（task-13/17）用 `/dev/dri/card0` legacy SETCRTC + dumb buffer + PRIME 实现，是**自制最小实现**，对
  “H7 在 commit 未完成时 DestroyBuffer/DestroyLayer”这类时序不一定有保护。
- 机制：H7 layer buffer 的释放时序与 DBY msm_gem 的引用/扫描出帧不匹配时，`msm_gem_free_object`/`put_pages`
  可能遇到仍在扫描的 buffer → 内核 oops（DBY display 驱动无 BUG_ON，但 UAF 会在其它代码路径 crash）→ panic。
  这是“仅 render 启动也复位”的一种可解释机制：render 启动会创建/销毁首帧 buffer 并尝试 Commit。
- 一次验证：trace 里看 reset 前最后的 `ioctl(card0, DRM_IOCTL_MODE_*)` 序列（是否 DESTROY_DUMB/RMFB 紧邻 crash）；
  离线复核 `work/graphics-vdi/prototype/` 的 FreeMem/Destroy 实现是否等待 page-flip 完成。若 composer_host 未运行，
  则本项降低优先级。

### C4【中】Mesa swrast 加载器/EGL 平台尝试 `/dev/dri` 或 libdrm 插件
- 证据：`libEGL_mesa.so`/`libgallium` 字符串 `Falling back to surfaceless swrast without DRM`、
  `Driver bug: Built without libdrm, yet looking for HW device`、`DRI_SWRastLoader/DRI_KopperLoader/DRI_DRI2Loader`；
  H7 另有 `system/lib64/chipset-sdk/libdrm.so`（标准 libdrm，含 `drmIoctl`）。
- 机制：若 EGL/Mesa 的 DRI2/Kopper 加载器在运行时 dlopen `libdrm.so`（环境里可能 find 到 chipset-sdk 版本）并打开
  `/dev/dri/card0`，标准 DRM ioctl 本身一般安全，但 **Kirin 假设的 mode/plane/format 与 DBY 不匹配**时，
  DBY DRM 的 `drm_atomic`/`drm_mode_*` 错误路径最坏可 oops（配合 panic_on_oops=1）。
- 一次验证：render trace 中是否出现 `openat("/dev/dri/card0")` + `drmIoctl` 系列；若没有，可排除。

### C5【中低】binder/HDF IPC 的内核路径（非图形，但 render 必经）
- 证据：render 与 samgr/HDF 的通信经 `/dev/binder`（H7 libipc 使用 `binder_transaction_data_secctx`、
  `BINDER_GET_SENDER_INFO`(b/32) 等；DBY stock **无 b/32**，返回 -EINVAL；DBY binder 有 access-token/secctx Huawei 扩展）。
- 机制：DBY binder 是 Huawei 4.19 私有改动版，若 H7 新事务类型/feature 与 DBY 处理不匹配，正常应返回 EINVAL；
  但 binder 事务对象生命周期复杂，极端情况下错误路径可能 oops。**不是图形专属**，samgr alone 已稳定，说明普通 IPC OK；
  render 引入的大量 binder 事务（含 fds）是差异点。
- 一次验证：render trace 最后动作若停在 binder 事务 → 优先排查；或对照 task-19 syscall 探针数据。

### C6【低】fb0 标准 ioctl 的其它调用者（displayengine_module/dss_enhance）
- `vendor/lib64/hw/libdisplayengine_module.so`、`passthrough/indirect/libdss_enhance.z.so` 也引用
  `/dev/graphics/fb0`。如果 render 路径拉起 display engine（亮度/效果），同样会在 DBY fb0 上做 Kirin 假设的操作。
  证据弱于 C2，但同属“fb0 双栈混用”风险。

### C7【低】ION / dma-buf / KGSL 的内核 BUG_ON
- H7 图形链**没有** `/dev/ion`、`/dev/kgsl-3d0` 引用（仅 `libmemdataplugin`/`libarkencoder` 提及 kgsl 字符串）；
  dma-buf 的 `BUG_ON(vmap_counter)` 只能由内核 importer 触发，用户态 mmap 不计入 vmap 计数。
- 若后续把 Adreno/KGSL 兼容层接进来，再评估 KGSL 的 `BUG_ON(!kgsl_context_detached)` 等路径。

### C8【低/需排除】复位并非内核 panic
- 机制：AP_S_PANIC 是 ABL 记录的“上次启动原因”，但 H7 watchdog_service/关键服务/critical-service 逻辑也可能
  导致复位被记录为 panic 类（需确认 ABL 的 sreason 语义）；另外 PMIC bark 已在 H7-ROUND20-22 单独定位过。
- 一次验证：在 H7 内读 `/proc/last_kmsg`/pstore 不可用；可让 preinit 在复位前把 `dmesg` 尾部持续写盘
  （或 tracer 里加 `syslog` 读取），区分“kernel panic”与“用户态主动/看门狗复位”。

## 实时验证的缺口与建议（与 Lead 的 tracer 对齐）

- 现有 tracer（`work/graphics-line/lead-render-trace/render_trace.c`，ds87/88/90 已注入）已能记录
  `open/openat/ioctl/mmap` 到 `/cache/h7-bringup/render-trace.log`。**关键缺口**：该 log 目前未被 pull 回 PC
  （ds87/88 的 `dsXX-logs/` 只有 diag/kmsg）。建议下一次 run 后 `adb pull /cache/h7-bringup/render-trace.log`，
  用本目录 `evidence/11-maleoon-ioctl-final.txt` 的请求号表直接比对“复位前最后几条 ioctl”：
  - 命中 `0x40045402/0xc01ccc01/0x40505007/0x40087819/0x80044601` → C1 相关（GPU/hvgr 路径）；
  - 命中 `drmIoctl`/`/dev/dri/card0` 系列 → C3/C4；
  - 命中 `/dev/graphics/fb0` + `0x4600/0x4611` → C2/C6；
  - 停在 `binder` 事务 → C5；
  - 完全没有以上、最后是普通 memfd/mmap → 更可能是 C8/non-kernel。
- 另一个 1 次实验即可判定 C1/C4：(a) 用空 stub bind 覆盖 `libmaleoon_v300.so` 强制 EGL 走 Mesa；
  (b) 若复位消失 → 根因在 Maleoon/hvgr 初始化路径；若复位仍在 → 排除 C1，转向 C2/C3/C5。
- 若需要 GPU 加速，正确方向是给 DBY KGSL 构建 **musl 版 Mesa/freedreno**（task-18 结论），
  而不是把 Android bionic Adreno 库或伪 hvgr0 节点塞进 H7。

## 静态分析置信度声明

本报告能确证的：H7 图形库的设备节点/ioctl 清单、DBY 侧节点存在性、DBY 显示/KGSL/ION/dma-buf 的 panic 门条件。
不能确证的：复位那一刻实际执行的内核动作（需要 trace/串口）。因此以上候选是“可解释 + 可验证”的排序，
不是最终根因结论；C1 是防守项（当前不成立，但未来很容易踩），C2/C3 是当前最值得用 1–2 次测试排除的方向。
