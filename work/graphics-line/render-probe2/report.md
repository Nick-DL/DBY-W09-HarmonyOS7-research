# R2 报告：render_service AT_SECURE 取证 / NEEDED 硬件触点拓扑 / H7 软件 Vulkan 可行性

任务：task-25（G2 图形线）。日期：2026-11-09。全部离线、只读分析，未接触实机。
工作目录：`work/graphics-line/render-probe2/`（报告 + 证据 + 采集脚本）。

数据来源：
- 供体 H7 镜像挂载：`/var/tmp/w10sys`(system)、`/var/tmp/w10mnt-vendor`、`/var/tmp/w10mnt-chip_prod`、`/var/tmp/w10mnt-sys_prod`；
- DBY 4.19 内核源码/defconfig：`/var/tmp/matepad11-kernel4-reference`；
- 已有运行证据：`outputs/graphics-line-ds91/{k91.txt,st91.txt,h91.bin}`、`outputs/graphics-line-ds92/{render-trace.log,preinit-status.txt}`、
  `outputs/candidate-final/`、`work/boot-image/h7/h7_preinit_v86..v89.c`（Lead 的 ds95/96 实验源码）。

---

## 0. 结论速览

| # | 问题 | 结论 | 置信度 |
|---|---|---|---|
| 1 | render_service 是否有 setuid / file capabilities？ | **都没有**。`/system/bin/render_service` 为 `0755 root root`，无 setuid/setgid 位；erofs 镜像上 `listxattr` 为空（无 `security.capability`），全镜像仅 `claw_sandbox` 带 setuid。 | 高（直接 stat/xattr） |
| 2 | H7 init 如何给 render_service 授 caps？ | 运行时授予，不是 file caps：`graphic.cfg: "caps": ["SYS_NICE"]`；H7 init 二进制含 `init_capability.c` / `capset` / `prctl PR_CAP_AMBIENT` / `Set keep capability` 字符串——fork 后由 init 用 `capset`+`prctl(PR_CAP_AMBIENT_RAISE)` 设置，**不产生 AT_SECURE**。 | 高（cfg + 二进制字符串） |
| 3 | 所以 LD_PRELOAD 被拒是 AT_SECURE 吗？ | **不是**。AT_SECURE 只由「exec 的文件带 setuid/setgid 位或 file caps」触发；本二进制两者皆无，且手动 launcher 以 root 运行（uid=euid）。 | 高 |
| 4 | 真正可能拒绝 preload 的机制？ | **H7 的 musl 是华为 namespace 补丁版**：loader 内有 `dlns_*` 一整套 namespace API 与校验（`load absolute_path ... check ns accessible failed`、`check_ld_dictionary ... is not permitted`），并按 `/etc/ld-musl-namespace-aarch64*.ini` 的 `[section.dir.map]`（`acquiescence=/vendor/bin:/data/local/tmp`、`systemscence=/system/bin`）选择 namespace 与允许的 lib 路径。**绝对路径 preload 也要过 namespace 可访问性/许可路径检查**。ds95 把探针放根路径 `/rdtrace.so`（不在任何 namespace lib.paths 中）大概率被这类校验拒绝；ds96 放 `/system/lib64/librtrace.so` 理论上在 `systemscence` 允许路径内，需实机确认另一层原因（见 §4）。 | 中高（loader 字符串直接证据；拒绝行为需实机日志确认） |
| 5 | 最早碰硬件/驱动的库与符号（H7 自身栈） | ① `librender_service_base.z.so` / `librender_service.z.so` 直接引用 `eglGetDisplay/eglInitialize/eglCreateContext` 和 `vkCreateInstance/vkEnumeratePhysicalDevices`；② `libEGL.so::LoadVendorDriver` → dlopen `/vendor/lib64/chipsetsdk/libEGL_impl.so`（symlink → `../passthrough/libEGL_impl.so` → **`libmaleoon_v300.so`**，其 SONAME 即 **`libhvgr.so`**，9.0MB，125 个构造器）→ 打开 `/dev/hvgr0` 等；③ `libvulkan.so`（Khronos loader 内核）扫描 `/vendor/etc/vulkan/icd.d/vulkan_driver_v350.json` → dlopen `/vendor/lib64/passthrough/libmaleoon_v300.so`（同一 libhvgr.so）→ `/dev/hvgr0`；④ 显示/composer VDI：`libdisplay_composer_vdi_impl.z.so` → `/dev/dpu_cmdlist`,`/dev/gfx_builtin`,`/dev/gfx_dp`,`/dev/gfx_offline`,`/dev/graphics/dpu_res`,`/dev/graphics/fb0`,`/dev/lcd_cdm`。 | 高（NEEDED 递归 + 字符串定位，见 §2/§5） |
| 6 | 哪个最可能触发 DBY 内核 panic？ | DBY 上真正存在的节点只有 `/dev/dri/card0`（msm_drm 1.3.0）、`/dev/graphics/fb0`（msm fb）、binder、kgsl；H7 专属节点（hvgr/dpu_cmdlist/gfx_*/lcd_cdm）**均不存在**（open 会 ENODEV/ENOENT，一般不 panic）。因此按「能打到 DBY 内核驱动」排序：**① `/dev/graphics/fb0`（H7 display VDI 的 fb 回退路径）> ② `/dev/dri/card0`（H7 Mesa/libdrm 直用 DRM；注意 H7 Mesa 明确 `GBM/DRM platform not built`，概率中低）> ③ 被 preinit 用错误 major mknod 的 H7 节点（例如把 Kirin 节点的 ioctl 打进别的驱动）> ④ `/dev/kgsl-3d0`（H7 不引用，出现即异常）**。若要坐实需实机 ftrace/printk（见 §6）。 | 中（依赖实机 mknod/回退行为，静态只能排序） |
| 7 | H7 有软件 Vulkan 吗？ | **没有**。全镜像无 `libvk_swiftshader/lavapipe/lvp/llvmpipe/swrast_dri`；唯一 Vulkan ICD 是 Maleoon 硬件驱动（`/vendor/lib64/passthrough/libmaleoon_v300.so`）。H7 的 Mesa 25（`libEGL_mesa.so`+`libgallium-25.0.1.so`）只带 `zink`（GL-on-Vulkan）与 swrast **加载器桩**，`llvmpipe` 0 命中、无 `*_dri.so`/`gallium/targets/dri` 目录 → 无软件光栅器可用。 | 高（文件+token 扫描） |
| 8 | 为 H7 musl 编译 lavapipe/SwiftShader 可行吗？ | 可行但工作量不同：**SwiftShader 优先**（CMake、aarch64 支持、musl 兼容性较好、产物体积 10~20MB、预计 1~2 天；需 musl/OHOS sysroot + libc++）；**lavapipe 较重**（Mesa meson + LLVM/llvmpipe 的 aarch64 musl 交叉构建，预计 3~7 天，体积大）。集成只需把 ICD .so + JSON 放到 overlay 的 `/vendor/lib64`、`/vendor/etc/vulkan/icd.d/`，或设 `VK_ICD_FILENAMES`/`VK_DRIVER_FILES`（H7 `libvulkan.so` 字符串已确认支持这两个环境变量）。 | 中（构建可行性高，实机 Vulkan loader 兼容性需最小验证） |

详见下面分节；全部证据在 `evidence/`，可复跑脚本见 §8。

---

## 1. AT_SECURE 判定（任务 1）

### 1.1 直接证据（文件属性 / xattr）

```
-rwxr-xr-x 1 root 2000 57720 /var/tmp/w10sys/system/bin/render_service
文件类型：ELF 64-bit LSB pie executable, ARM aarch64, interpreter /lib/ld-musl-aarch64.so.1
DT_NEEDED: librender_service.z.so librender_service_base.z.so libutils.z.so libhilog.so
           libipc_single.z.so libc.so libc++.so
listxattr(): [] （无 security.capability / 无任何 xattr）
全镜像 setuid/setgid 文件：仅 /system/bin/claw_sandbox
```
> 推断：若内核在 exec 时命中 setuid 位或 file caps，会给新进程置 `AT_SECURE=1`，
> 随后 musl 的 `secure_getenv("LD_PRELOAD")` 返回 NULL → preload 被忽略。render_service
> **两者都没有**，因此 AT_SECURE 不成立。

### 1.2 H7 init 的 caps 授予方式（运行时）

- `/system/etc/init/graphic.cfg` 的 render_service：`"caps" : ["SYS_NICE"]`；
- H7 init 二进制字符串：`init_capability.c`、`capset`、`Set capability fail`、
  `prctl PR_CAP_AMBIENT failed`、`Service ... failed to set ambient capability.`、
  `failed to set keep capability.`；
- 参考 OpenHarmony 6.1 源码 `services/init/init_capability.c`（本仓库
  `work/openharmony-init-reference/`）也是 fork 后在子进程里 `capset()` +
  `prctl(PR_CAP_AMBIENT_RAISE)`，**不是给文件写 xattr**。
- 另：手动 launcher 由 preinit clone 后直接 exec/root 运行（v86~v89 均如此），

**结论：AT_SECURE = false；LD_PRELOAD 被忽略不能用 AT_SECURE 解释。**
（实机复核：`ls -l /system/bin/render_service`、`getcap /system/bin/render_service`、
`cat /proc/<pid>/status | grep -E 'Cap(Eff|Amb)|NoNewPrivs'`，预期无 setuid、无 caps xattr。）

---

## 2. NEEDED 递归拓扑与硬件触点（任务 2）

### 2.1 总览（完整数据见 `evidence/topology.txt` / `topology.csv`）

- `render_service` 顶层 NEEDED（7 个）：`librender_service.z.so`、`librender_service_base.z.so`、
  `libutils.z.so`、`libhilog.so`、`libipc_single.z.so`、`libc.so`、`libc++.so`；
- 递归展开（depth≤6）共 **339 个库**；`librender_service.z.so` 自己 NEEDED 46 个，含
  `libEGL.so`、`libGLESv3.so`、`libvulkan.so`、`libcomposer.z.so`、`libvsync.z.so`、
  `libskia_canvaskit.z.so`、`lib2d_graphics.z.so`、`libhyper_graphic_manager.z.so`、
  `libdisplay_composer_hdi_impl_1.5.z.so` 等；
- 关键库 `init_array`：`librender_service.z.so` 3416B、`librender_service_base.z.so` 有构造器、
  `libvulkan.so` 40B（5 个）、`libmaleoon_v300.so` 1000B（**125 个构造器**）。

### 2.2 最早硬件/驱动触点（按“H7 用户态调用语义”排序）

| 顺序 | 库/符号 | 证据 | 触达的内核接口 |
|---|---|---|---|
| T0 | `librender_service_base.z.so` / `librender_service.z.so` 直接调用 `eglGetDisplay/eglInitialize/eglCreateContext`、`vkCreateInstance/vkEnumeratePhysicalDevices` | `grep -rla eglGetDisplay`：librender_service_base 等；`grep vkCreateInstance`：librender_service_base/z、libskia_canvaskit 等 | 用户态 API，尚不碰内核 |
| T1 | `libEGL.so` → `LoadVendorDriver` → dlopen `/vendor/lib64/chipsetsdk/libEGL_impl.so` | libEGL.so 内字符串偏移 0x10b59(`libEGL_impl`)、0x1a8f/0xb06b(`LoadVendorDriver`)；chipsetsdk 符号链接：`libEGL_impl.so -> ../passthrough/libEGL_impl.so -> libmaleoon_v300.so` | `libmaleoon_v300.so` 打开 `/dev/hvgr0`、`/dev/hisi_perf_ctrl`、`/dev/scene_ctrl`（strings 偏移 0x34e1d / 0x1ee2e / 0x496f1） |
| T2 | `libvulkan.so`（Khronos loader + OHOS 依赖）→ ICD manifest → dlopen `libmaleoon_v300.so` | `/vendor/etc/vulkan/icd.d/vulkan_driver_v350.json`：`"library_path": "/vendor/lib64/passthrough/libmaleoon_v300.so"`；`libvulkan.so` strings：`loader_icd_scan`、`Searching for driver manifest files`、`vulkan/icd.d`、`VK_ICD_FILENAMES`、`VK_DRIVER_FILES` | 同上 `/dev/hvgr0`（libhvgr.so = libmaleoon_v300.so，SONAME 已确认） |
| T3 | `libdisplay_composer_vdi_impl.z.so`（vendor） | strings：`/dev/dpu_cmdlist`、`/dev/gfx_builtin`、`/dev/gfx_dp`、`/dev/gfx_offline`、`/dev/graphics/dpu_res`、`/dev/graphics/fb0`、`/dev/lcd_cdm` | H7 Kirin 显示内核接口（DPU cmdlist / LCD） |
| T4 | `libdisplay_composer_hdi_impl_1.5.z.so`（depth3，经 librender_service NEEDED 链） | NEEDED 递归拓扑 | HDF/HDI 服务（binder），内核触点取决于 HDF 驱动 |
| T5 | `libskia_canvaskit.z.so` / `libgallium-25.0.1.so` | `libgallium` 含 zink；`libskia_canvaskit` 含 `llvmpipe` 字样（Skia GPU workaround 列表，非驱动） | 一般不走内核（无 llvmpipe 驱动） |

补充：
- `libmaleoon_v300.so`：SONAME `libhvgr.so`，NEEDED `libbishenggpucompiler_v350.so.15`、
  `libsurface.z.so`、`libdmabufheap.z.so`、`libgralloc_priv.z.so`、`libffrt.so` 等；
  125 个构造器；strings 有 `HVGR Vulkan Driver`、`HVGR fault, cmdMemAllocator=%p`、
  `/dev/hvgr0`、`/dev/hisi_perf_ctrl`、`/dev/scene_ctrl`。**它是 H7 EGL/GLES/Vulkan/OpenCL
  的唯一 vendor 实现**（chipsetsdk 下 EGL/GLESv1/2/3/OpenCL_impl 全部符号链接到它）。
- H7 显示栈（vendor）：`libdisplay_composer_vdi_impl.z.so`、`libdisplayengine_module.so`、
  `libdisplayengine_driver.z.so`、`libdisplay_hdr_engine.so`、`libdisplay_deg_engine.so`、
  `libdisplay_composer_service_1.5.z.so`、`libcomposer_buffer_cache.z.so` 等。

### 2.3 DBY 上真实存在/缺失的节点（来自 ds91 kmsg，实际启动日志）

- 存在且已被使用：`/dev/dri/card0`（`[drm] Initialized msm_drm 1.3.0 ... on minor 0`；
  ds91 内还有 `drm2 legacy setcrtc=0/ok=1`、`planeres` 等使用者日志）、
  `/dev/graphics/fb0`（`msm_drm: fb0: msm frame buffer device`）、`/dev/binder`、
  `/dev/kgsl-3d0`（Adreno，H7 不引用）、`/dev/memcg` 等。
- 缺失（H7 专属，被 libmaleoon / display VDI 使用）：`/dev/hvgr0`、`/dev/dpu_cmdlist`、
  `/dev/gfx_builtin`、`/dev/gfx_dp`、`/dev/gfx_offline`、`/dev/graphics/dpu_res`、
  `/dev/lcd_cdm`、`/dev/hisi_perf_ctrl`、`/dev/scene_ctrl`。
- 结论：H7 栈的“最早硬件触点”本身在 DBY 上大多 open 失败（ENOENT/ENODEV，通常不会
  内核 panic）；**真正能执行到 DBY 内核驱动的，只有这些节点被 preinit 手工 mknod 或
  回退路径选中的情况**。v86~v89 launcher 里手工 mknod 了 `/dev/dri/card0`(226,0)；
  v87 还有 `vdi chroot card0` 自测（ds91 日志中 `[pid=init]drm2 legacy setcrtc` 即其痕迹）。

### 2.4 “最可能触发内核 panic”排序（结合 DBY 实际驱动）

| 排序 | 候选 | 理由/证据 | 风险判断 |
|---|---|---|---|
| 1 | **`/dev/graphics/fb0`（msm fb）被 H7 display VDI 使用** | H7 `libdisplay_composer_vdi_impl.z.so` 有 `/dev/graphics/fb0` 字符串；DBY 上 fb0 属于 msm_drm 的 fbdev 兼容层；H7 可能发 `FBIO*`/私有 ioctl 或 mmap 后写屏 | 中：fb ioctl 多数通用，但 H7 私有命令/参数不匹配时可能进 msm fb 的异常分支 |
| 2 | **`/dev/dri/card0`（msm DRM）被 H7 直接 DRM 调用** | DBY 有 msm_drm mini0；v86+ preinit 手工 mknod 了 card0；ds91 日志显示有 `drm2 legacy setcrtc` 使用痕迹。H7 侧 `libdrm_taihe/libdrm_service/libdisplay_composer_*` 通过服务/代理，但 H7 Mesa（libEGL_mesa/libgallium）明确 `GBM/DRM platform not built`，理论上不会直用 DRM | 中低：若某库绕过服务直接用 DRM，msm DRM 对 H7 参数可能异常 |
| 3 | **被 preinit mknod 的 H7 节点打到错误 major**（例如把 `/dev/dpu_cmdlist` 之类映射到别的 driver） | 目前 v86~v89 只 mknod 了 card0（226:0），没 mknod H7 节点；若后续为了“骗过” H7 驱动而手工 mknod，反而可能把 ioctl 打进不相干驱动 | 取决于后续实验，需避免乱 mknod |
| 4 | **`/dev/hvgr0`（libhvgr.so）** | H7 EGL/Vulkan 第一触点；DBY 无此驱动，open 失败→H7 库报错退出，通常不 panic；若被 mknod 成真实但错误的 major 才危险 | 静态看低；但它是“H7 最早碰 GPU 驱动”的事实位置 |
| 5 | `/dev/kgsl-3d0` | H7 用户态无引用；若出现说明有 Adreno 兼容层，DBY kgsl 对异常 ioctl 可能 panic | 低（当前无证据） |

> 真实 panic 点仍建议用**动态证据**坐实：v89 已布 ftrace；建议同时
> ① 在 preinit 里把 `/proc/sys/kernel/printk` 调高（`echo 8 > /proc/sys/kernel/printk`）
>   并保留持续读 `/proc/kmsg` 的落盘进程（panic 文本才可能进 cache）；
> ② 启动 render 后 2~6s 内若复位，trace/printk 的最后设备调用即答案。
> 我们的 syscall 探针（`work/graphics-line/syscall-probe/`）修好 preload 注入后可直接给出
> “最后 open/ioctl 的 P=/dev/xxx + req 解码”，与本报告的静态排序互为验证。

---

## 3. H7 软件 Vulkan / 软件 GL 现状（任务 3）

### 3.1 扫描结论（证据：`evidence/software-vulkan-scan.txt`、`mesa-stack.txt`、`mesa-driver-verify.txt`）

| 检查项 | 结果 |
|---|---|
| `libvk_swiftshader.so` / SwiftShader / `lavapipe` / `lvp` / `libvulkan_lvp.so` | **全镜像 0 命中**（文件名与 strings 均无） |
| `llvmpipe` / `swrast` 软件光栅器驱动 | `llvmpipe` 仅出现在 `libskia_canvaskit` 的 Skia GPU workaround 字符串；`libgallium` 中 `llvmpipe=0`；无 `*_dri.so`、无 `gallium/targets/dri` 目录 → **驱动模块不存在** |
| H7 Mesa 组件 | 有 `libEGL_mesa.so`(260KB) + `libgallium-25.0.1.so`(15.6MB)；`libgallium` 含 **zink**（32 处）与 `DRI_SWRastLoader` 等加载器桩；`libEGL_mesa` strings：`GBM/DRM platform not built`、`Android platform not built`、`X11 platform not built`、`Falling back to surfaceless swrast without DRM`——**只有构建桩，没有 swrast 驱动** |
| Vulkan ICD | 唯一：`/vendor/etc/vulkan/icd.d/vulkan_driver_v350.json` → `/vendor/lib64/passthrough/libmaleoon_v300.so`（H7 Maleoon GPU，硬件） |
| Vulkan loader | H7 `libvulkan.so` 是标准 Khronos loader 内核（`loader_icd_scan` 等）+ OHOS NEEDED 依赖；支持 `VK_ICD_FILENAMES`、`VK_DRIVER_FILES`、`VK_LOADER_DRIVERS_SELECT`、`VK_LOADER_DEBUG`、`VK_LAYER_PATH` |
| render_service 对 GPU 的依赖强度 | `librender_service_base.z.so`/`librender_service.z.so` 有 `Failed to load Vulkan library`、`Failed to find GPUs with Vulkan support`、`Failed to get Vulkan function pointers`、`VulkanErrorCallback Kill Process, pid:...`、`drawing is opened, gpu type is %s` 等字符串 → **没有可用 Vulkan/GPU 时很可能直接杀进程**；CPU 路径（CanvasDrawing/CreateCpuSurface）只服务 self-drawing 节点，不能替代整屏合成 |

**结论：H7 自带用户空间没有任何可用的软件 Vulkan/软件 GL 兜底。**
（“H7 Mesa 为 zink→Vulkan”成立：zink 在 libgallium 里；但 zink 需要 Vulkan 驱动，
现只有 Maleoon 硬件 ICD，没有 lavapipe 时 zink 也无软件后端；swrast 驱动文件缺失。）

### 3.2 为 H7 musl 编译 lavapipe / SwiftShader 的可行性

前置条件（两者共同）：
- 目标 ABI：aarch64 **musl**（H7 `/lib/ld-musl-aarch64.so.1`；可用现成 H7 sysroot 中的
  `libc.so/libc++.so/libm` 等，或 musl-cross-make 构建工具链）；
- 产物形式：`libvk_swiftshader.so` 或 `libvulkan_lvp.so` + ICD JSON；
- 集成：overlay upper 放 `/vendor/lib64/<lib>` + `/vendor/etc/vulkan/icd.d/<name>.json`，
  或给 render 进程 `VK_ICD_FILENAMES=/path/xxx.json`（H7 loader 支持）；
- 注意 H7 `libvulkan.so` 的 NEEDED（samgr/ipc/appexecfwk）只是 loader 自身增强，
  软件 ICD 仅需满足 musl ABI 与 dlopen 要求。

| 方案 | 依赖/构建 | 体积 | 预估工作量 | 风险 |
|---|---|---|---|---|
| **SwiftShader**（推荐） | CMake；自带 Reactor/LLVM fork；需 libc++、pthread；aarch64 支持完善；musl 可编译（避免 glibc 专有 API 即可） | 10~20MB（单 libvk_swiftshader.so） | 1~2 天（工具链+裁剪构建+ICD JSON 联调） | 中低：musl/OHOS 头文件差异、线程/内存限制；性能低但 OOBE 足够 |
| **Mesa lavapipe（lvp）** | meson + Python + LLVM（llvmpipe 必需）aarch64 musl 交叉构建；建议用 H7 同版 Mesa 25.0.1 源码对齐 | 数十 MB（含 LLVM 运行库） | 3~7 天 | 中高：LLVM 交叉构建链长、musl 兼容、裁剪配置复杂；性能尚可 |
| 折中：复用 H7 `libgallium` 构建 llvmpipe DRI/或 zink+lavapipe | 需要 Mesa 源码与 H7 构建参数；libgallium 目前缺 llvmpipe 后端，无法仅靠配置启用 | 中 | 3~5 天 | 高：需要匹配 H7 的 Mesa 构建选项 |
| 非 Vulkan 兜底（仅要 OOBE 亮屏） | preinit 直接用已有 fb/DRM 绘图能力画 OOBE 页面并截图证明；或 H7 CanvasDrawing CPU 路径（覆盖面有限） | 0 | 0.5 天 | 不满足“完整 HMOS7 OOBE”目标，但可先验证 UI 资源/流程 |

### 3.3 软件 Vulkan 的最小验证方式（离线即可）

1. 用 SwiftShader/lavapipe 构建出 `libvk_swiftshader.so`/`libvulkan_lvp.so` + `icd.json`；
2. 用 WSL 的 `aarch64-linux-gnu` + H7 musl 编译一个最小 payload（类似
   `work/graphics-line/syscall-probe/tests/run_qemu_selftest.sh` 里对 libc 的用法）：
   `vkEnumerateInstanceExtensionProperties → vkCreateInstance → vkEnumeratePhysicalDevices`，
   设置 `VK_ICD_FILENAMES=<json>`；
3. 在 qemu-aarch64（已装，`-L /var/tmp/w10sys/system`，`LD_LIBRARY_PATH` 指向 H7 lib64 各子目录）
   下运行，期望 `vkEnumeratePhysicalDevices` 返回 1 个软件设备（SwiftShader/lavapipe）；
4. 实机：把 ICD 放 overlay 后启动 render，观察是否还出现 `Failed to find GPUs with Vulkan support`
   / `VulkanErrorCallback Kill Process`，以及 `drawing is opened, gpu type is ...` 是否打印、
   是否还 2~6s 复位。

---

## 4. LD_PRELOAD 被拒的“真实原因”核查与下一步（任务 1 的延伸）

### 4.1 已排除：AT_SECURE / file caps / setuid

见 §1：render_service 0755、无 xattr、caps 由 init 运行时 `capset/PR_CAP_AMBIENT` 设置。
因此 ds95/96 “render 进程里始终没有日志”不能用 AT_SECURE 解释。

### 4.2 强候选：H7 华为 musl 的 namespace 策略（对绝对路径 preload 的额外校验）

证据（`evidence/loader-namespace.txt`、`loader-policy-files.txt`）：
- H7 loader `/system/lib/ld-musl-aarch64.so.1` 导出 `dlns_set_namespace_lib_path`、
  `dlns_set_namespace_separated`、`dlns_set_namespace_permitted_paths`、
  `dlns_set_namespace_allowed_libs`、`dlns_set_ld_permitted_path` 等；
- 它读取 `/etc/ld-musl-namespace-%s.ini`（`-flex`/`-New` 变体也存在）并按 ini
  `[section.dir.map]` 把**可执行文件所在目录**映射到 namespace：
  `acquiescence = /vendor/bin:/data/local/tmp`、`systemscence = /system/bin`；
- 每个 namespace 有 `lib.paths` 与 `inherits...shared.libs` 白名单；
- loader 字符串明确有 **绝对路径加载 + namespace 可访问性**校验日志：
  `load absolute_path %{public}s: check ns accessible failed namespace=%{public}s.`、
  `Open library: check ns accessible failed, name %{public}s namespace %{public}s.`、
  `check_ld_dictionary input path:%{public}s is not permitted, permitted_path=%{public}s`。
  → 说明 **`LD_PRELOAD` 的绝对路径也会走 namespace 允许路径检查**。
- `render_service` 位于 `/system/bin` → 命中 `systemscence`；ds95 的探针放在 **根路径
  `/rdtrace.so`**，不属于任何 namespace 的 lib.paths/许可路径 → 最可能被上述校验拒绝
  （loader 通常打印 "check ns accessible failed" 并跳过 preload）。
- ds96 改用 `/system/lib64/librtrace.so`（在 `systemscence` 的 default.lib.paths 内）
  理论上应通过；但仍无日志，说明还有第二层原因，需实机按 §4.3 检查（候选：设备在
  launcher 的 20s 定时之前已复位导致 render 从未启动；overlay upper 文件在 chroot 内
  不可见；execve 失败/ENOENT；SELinux）。

### 4.3 建议的实机/构建核查（低成本、按顺序）

1. **确认 render 是否真的执行过**：v87~v89 launcher 在 execve 前向 `/dev/kmsg` 写
   `R87-EXEC-RENDER execve now`；核对 kmsg 中该 marker 与复位时刻。若无 marker → 设备在
   20s 定时前已复位，render 未启动，“无日志”是伪问题。
2. **捕获 execve/loader 错误**：在 launcher 子进程里 `dup2` 把 stderr 重定向到
   `/cache/h7-bringup/render-exec.err`（或先 open 该文件再 execve），musl loader 会打印
   `Error loading shared library ...` / `cannot preload ...` / `check ns accessible failed`。
3. **用已知动态工具做对照**：在相同 chroot/env 下 exec `/system/bin/param`（或 `samgr`）
   并带同一 `LD_PRELOAD`；探针支持 `RTRACE_TARGET=param`。若 param 有 `F=L` 而 render 没有
   → 是 render 特例（AT_SECURE/SELinux/namespace comm 规则）；若都没有 → LD_PRELOAD 路径
   或 namespace 校验问题。
4. **把探针放到 namespace 允许路径**：`/system/lib64/librtrace.so`（ds96 已这么做），
   并确认在 **chroot 内** `ls -l /system/lib64/librtrace.so` 可见、可读（overlay upper 新增
   文件；如果 overlay 在 `upperdir` 里被后续 copy 覆盖，需确认）。
5. **改用 cfg env 注入（更贴近 H7 正常路径）**：overlay 复制 `/system/etc/init/graphic.cfg`，
   在 render_service 服务对象里加 `"env" : ["LD_PRELOAD=/system/lib64/librtrace.so"]`，
   由 H7 init 自己 fork/exec（它会正常设置 uid/gid/secon/环境），比 preinit 手工 launcher
   更接近 H7 原生行为；这样也能区分“namespace 策略 vs launcher 环境”问题。
6. **SELinux 排除**：若 `dmesg | grep avc` 有 render_service 的 denied，先到 permissive 或
   放松 overlay 文件标签。

---

## 5. 证据文件索引（`render-probe2/`）

| 文件 | 内容 |
|---|---|
| `report.md` | 本报告 |
| `conclusions.md` | 结论表（给 Lead 的速查版） |
| `needed_topology.py` + `topology.txt` / `topology.csv` | NEEDED 递归拓扑（339 库）、init_array、/dev 命中、dlopen 引用 |
| `devices_hits.txt` / `driver_hits.txt` | 各库 /dev 与关键驱动 token（hvgr/EGL_impl/LoadVendorDriver/libhvgr/mali…）定位 |
| `probe_at_secure.sh` | setuid/xattr/caps 采集（可复跑） |
| `probe_driver_stack.sh` + `evidence/driver-libs-*.txt`、`egl-strings.txt`、`software-vulkan-scan.txt` | 驱动栈与软件 Vulkan 扫描 |
| `probe_graphics_stack2.sh` + `evidence/impl-libs.txt`、`impl-symlinks.txt`、`hvgr-hits.txt`、`mesa-stack.txt`、`vulkan-icd.txt`、`vulkan-driver.txt` | EGL/GLES impl 符号链接 = libmaleoon_v300.so、Mesa/zink、Vulkan ICD |
| `probe_extra.sh` + `evidence/api-callers.txt`、`maleoon.txt`、`mesa-driver-verify.txt`、`ctor-order.txt` | EGL/Vulkan 调用者、Maleoon 依赖、Mesa 驱动真实性、ctor 顺序实验 |
| `probe_loader_namespace.sh` + `evidence/loader-namespace.txt`、`loader-policy-files.txt` | H7 musl namespace 补丁与 LD_PRELOAD 校验字符串 |
| `probe_final.sh` + `evidence/vendor-dev-refs.txt`、`render-gpu-switch.txt`、`libvulkan-paths.txt`、`maleoon-deps.txt`、`render-cfg.txt`、`mesa-users.txt` | vendor 显示库 /dev 引用、render GPU/Vulkan 依赖字符串、maleoon 依赖 |
| `probe_last.sh` + `evidence/render-mode-keys.txt`、`vulkan-env.txt`、`dby-kernel-config.txt`、`hvgr-details.txt`、`render-egl-strings.txt` | render 模式/GPU 开关字符串、Vulkan env 支持、DBY 内核 defconfig |
| `probe_loader_path.sh` / `check_loader_path.sh` + `evidence/loader-path.txt`、`needed-resolve.txt` | ld-musl path 文件（含 ndk 等）、launcher LD_LIBRARY_PATH 可解析性 |

复跑：
```bash
cd work/graphics-line/render-probe2
bash probe_at_secure.sh
python3 needed_topology.py
bash probe_driver_stack.sh && bash probe_graphics_stack2.sh
bash probe_extra.sh && bash probe_loader_namespace.sh && bash probe_final.sh && bash probe_last.sh
```

---

## 6. 实机验证计划（建议 Lead 执行，优先级从上到下）

1. **先确认“render 是否真的起来”**（成本最低）：核对 launcher 的 `R87-EXEC-RENDER` kmsg
   marker 时刻与复位时刻；若 marker 缺失/晚于复位，则调整 launcher 延迟（20s 太晚，可
   缩短到 6~8s 或由 H7 init 的 boot 流程触发），而不是继续查 preload。
2. **捕获 loader/exec 错误**：launcher 子进程 stderr 落盘到 `/cache/h7-bringup/render-exec.err`。
3. **修 LD_PRELOAD 注入路径**：探针固定放 `/system/lib64/librtrace.so`（namespace 允许路径），
   并且优先用 `graphic.cfg` 的 `"env"` 由 H7 init 注入（见 `work/graphics-line/syscall-probe/inject/02-graphic-cfg-env.md`），
   避免手工 launcher 的 namespace/环境差异。
4. **对照实验**：同 env 下启动 `/system/bin/param` 带探针（`RTRACE_TARGET=param`），验证
   注入链路；再对 render。
5. **抓 panic 文本**：preinit 早期写 `/proc/sys/kernel/printk=8`，并保持 kmsg 落盘进程；
   结合 v89 的 ftrace dump（`/cache/h7-bringup/ftrace-last.txt`），看最后调用的内核函数/
   设备；若 ftrace 显示是 fb0/card0，则与本报告 §2.4 的排序吻合。
6. **软件 Vulkan 最小验证**：按 §3.3 先离线验证 SwiftShader/lavapipe 产物可被 H7
   `libvulkan.so` 加载，再上机；成功后 render 不再杀进程/复位即可继续 OOBE 流程。

---

## 7. 限制与声明

- 本报告全部为离线静态分析 + 已有日志复核，**未接触实机**，未修改 `work/boot-image` 源码，
  只写 `work/graphics-line/render-probe2/`；
- “namespace 策略拒绝 preload”为基于 loader 字符串与 ini 的高置信推断，最终需实机
  loader 日志确认（§4.3 已给出捕获方法）；
- “DBY panic 候选排序”受限于 DBY 实际内核配置/节点 mknod 行为，最终应由 ftrace/printk
  动态证据闭环；
- 软件 Vulkan 工作量估计为工程经验值，实际取决于工具链与裁剪目标。
