# R2 结论表（render_probe2）——给 Lead 的速查版

日期：2026-11-09。完整论证见 `report.md`，证据见 `evidence/`。

## A. AT_SECURE / LD_PRELOAD 被拒

| 检查项 | 结论 | 证据 |
|---|---|---|
| render_service 有 setuid 位？ | **否**（`-rwxr-xr-x root`，全镜像仅 `claw_sandbox` 带 setuid） | `evidence/at-secure.txt` |
| render_service 有 file caps（security.capability xattr）？ | **否**（erofs 上 `listxattr()` 为空） | `evidence/at-secure.txt` |
| H7 init 如何授 caps？ | 运行时 `capset` + `prctl(PR_CAP_AMBIENT_RAISE)`（`init_capability.c` 字符串），非 file caps | `evidence/at-secure.txt` |
| 所以 `LD_PRELOAD` 被拒是 AT_SECURE 吗？ | **不是。AT_SECURE=false，LD_PRELOAD 本应生效** | 同上 |
| 实际拒绝机制（高置信推断） | H7 的 musl 是**华为 namespace 补丁版**（`dlns_*` API + `/etc/ld-musl-namespace-aarch64*.ini`）；绝对路径 preload 也要过 namespace 可访问性/许可路径校验。ds95 的 `/rdtrace.so` 在根路径，不在任何 namespace `lib.paths` → 被拒；ds96 的 `/system/lib64/librtrace.so` 在 `systemscence` 允许路径内，理论上应加载——需实机确认第二层原因 | `evidence/loader-namespace.txt`、`loader-policy-files.txt`、`video` §4 |
| ds96 仍无日志的第二层候选（按概率） | ① 设备在 launcher 20s 定时前已复位，render 未执行（核对 `R87-EXEC-RENDER` marker 与复位时刻）；② overlay upper 的 `/system/lib64/librtrace.so` 在 chroot 内不可见/不可读；③ execve 失败未捕获 errno；④ SELinux | `report.md` §4.3 |
| 建议修复 | 探针固定放 `/system/lib64/librtrace.so`；优先用 `graphic.cfg` 的 `"env"` 由 H7 init 注入（`syscall-probe/inject/02-graphic-cfg-env.md`）；launcher 子进程 stderr 落盘 `/cache/h7-bringup/render-exec.err`；同 env 先对 `/system/bin/param` 做对照（`RTRACE_TARGET=param`） | `report.md` §4.3 |

## B. NEEDED 拓扑与最早硬件触点（H7 栈）

| 顺序 | 库/符号 | 触达接口 |
|---|---|---|
| T0 | `librender_service_base.z.so` / `librender_service.z.so`：`eglGetDisplay`/`eglInitialize`/`eglCreateContext`、`vkCreateInstance`/`vkEnumeratePhysicalDevices` | 用户态 API |
| T1 | `libEGL.so` → `LoadVendorDriver` → dlopen `/vendor/lib64/chipsetsdk/libEGL_impl.so`（symlink → `../passthrough/libEGL_impl.so` → **libmaleoon_v300.so = SONAME libhvgr.so**） | `/dev/hvgr0`、`/dev/hisi_perf_ctrl`、`/dev/scene_ctrl` |
| T2 | `libvulkan.so`（Khronos loader）→ `/vendor/etc/vulkan/icd.d/vulkan_driver_v350.json` → dlopen `/vendor/lib64/passthrough/libmaleoon_v300.so` | 同上 `/dev/hvgr0` |
| T3 | `libdisplay_composer_vdi_impl.z.so`（vendor） | `/dev/dpu_cmdlist`、`/dev/gfx_builtin`、`/dev/gfx_dp`、`/dev/gfx_offline`、`/dev/graphics/dpu_res`、`/dev/graphics/fb0`、`/dev/lcd_cdm` |
| T4 | `libdisplay_composer_hdi_impl_1.5.z.so`（depth3） | HDF/HDI 服务（binder），内核触点取决于 HDF（DBY 无） |

拓扑规模：`render_service` 7 个顶层 NEEDED，递归 339 个库（depth≤6）；
`libmaleoon_v300.so` 9.0MB、125 个构造器，是 EGL/GLES/Vulkan/OpenCL 的唯一 vendor 实现。

## C. “最可能触发 DBY 内核 panic”排序

DBY 现有节点（ds91 kmsg 实测）：`/dev/dri/card0`(msm_drm 1.3.0)、`/dev/graphics/fb0`(msm fb)、binder、kgsl；
H7 专属节点（hvgr/dpu_cmdlist/gfx_*/lcd_cdm）**全部缺失**（open 失败通常不 panic）。

| 排序 | 候选 | 理由 |
|---|---|---|
| 1 | **`/dev/graphics/fb0`**（H7 display VDI 回退） | H7 display VDI 有 `/dev/graphics/fb0` 字符串；DBY 上该节点属 msm fb；H7 ioctl/参数不匹配时风险中 |
| 2 | **`/dev/dri/card0`**（H7 直接 DRM） | v86+ preinit 手工 mknod 了 card0；ds91 有 `drm2 legacy setcrtc` 使用痕迹；H7 Mesa 明确 `GBM/DRM platform not built` → 直用概率中低 |
| 3 | **被 mknod 成错误 major 的 H7 节点** | 若后续为“骗过”H7 驱动而手工 mknod，可能把 ioctl 打进不相干驱动（危险，勿乱 mknod） |
| 4 | `/dev/hvgr0`（libhvgr.so） | H7 第一 GPU 触点；DBY 无驱动→ENOENT，静态风险低；是"最早碰 GPU 驱动"的事实位置 |
| 5 | `/dev/kgsl-3d0` | H7 不引用；若出现即异常 |

坐实方式：preinit 调高 `/proc/sys/kernel/printk`（echo 8）+ 持续 kmsg 落盘；用 v89 已布的
ftrace dump（`/cache/h7-bringup/ftrace-last.txt`）；我们的 syscall 探针修好注入后直接给
“最后 open/ioctl 的 P=/dev/xxx + req 解码”。

## D. H7 软件 Vulkan / 软件 GL

| 检查 | 结果 |
|---|---|
| lavapipe / SwiftShader / libvk_swiftshader / libvulkan_lvp | **全镜像 0 命中** |
| llvmpipe / swrast 软件光栅器 | `libgallium` 中 `llvmpipe=0`；无 `*_dri.so`、无 `gallium/targets/dri`；只有 `DRI_SWRastLoader` 等加载器桩 |
| H7 Mesa 25 | 有 `libEGL_mesa.so` + `libgallium-25.0.1.so`，含 **zink**（GL-on-Vulkan）；但 `GBM/DRM/Android/X11 platform not built`，仅 surfaceless swrast 桩 → 不能作软件 GL 兜底 |
| 唯一 Vulkan ICD | `/vendor/lib64/passthrough/libmaleoon_v300.so`（H7 Maleoon GPU，硬件） |
| render 对 GPU 依赖 | `Failed to load Vulkan library`、`Failed to find GPUs with Vulkan support`、`VulkanErrorCallback Kill Process` → 无 Vulkan 时很可能杀进程 |
| **结论** | **H7 无任何可用软件 Vulkan/软件 GL，需自行提供软件 ICD** |

**SwiftShader（推荐）**：CMake + 自带 Reactor/LLVM；aarch64 支持；musl 可编译；产物
10~20MB（单 libvk_swiftshader.so）；预计 1~2 天；集成 = `/vendor/lib64/libvk_swiftshader.so`
+ `/vendor/etc/vulkan/icd.d/swiftshader.json`，或 `VK_ICD_FILENAMES`（H7 libvulkan 已确认支持）。
**lavapipe**：Mesa meson + LLVM(llvmpipe) aarch64 musl 交叉构建，3~7 天、体积大；建议用
H7 同版 Mesa 25.0.1 对齐。
**最小验证**：aarch64 musl 小 payload 调 `vkCreateInstance/vkEnumeratePhysicalDevices`，
`VK_ICD_FILENAMES` 指向软件 ICD，先在 qemu+H7 musl 下跑通，再上机看 render 是否还复位。

## E. 给 Lead 的下一步（按优先级）

1. 核对 `R87-EXEC-RENDER` marker 与复位时刻 → 先确认 render 真的执行了（20s 定时是否太晚）。
2. launcher 子进程 stderr 落盘 `/cache/h7-bringup/render-exec.err`，抓 musl loader 错误。
3. 探针放 `/system/lib64/librtrace.so` + 用 graphic.cfg `"env"` 由 H7 init 注入；先对
   `/system/bin/param` 做同 env 对照（`RTRACE_TARGET=param`）。
4. preinit 提高 printk + 保留 kmsg 落盘；用 v89 ftrace dump 抓最后内核函数/设备。
5. 软件 Vulkan：先做 SwiftShader 离线产物 + qemu 最小验证，再上机替换 Maleoon ICD/追加副 ICD。
