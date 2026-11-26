# 最小实机验证建议（1–2 次测试）

前置：所有测试都**不改设备分区、不刷 vendor/system**；只用 recovery/ramdisk 测试镜像（既有 flash-session 通道），
证据用 harness-v2 采集。测试目标不是"跑通 DBY 图形库"（已判定不可行），而是**判定 H7 自带 Mesa 软件兜底是否可行**。

---

## Test 1（必做，1 次）：屏蔽 Maleoon vendor impl → 看 H7 是否走 Mesa 且 render_service 不复位

**镜像改动**（Lead 合并到 v71+ 的 preinit）：
1. 打包一个 `/dby-rt/empty`（0 字节文件）进 initramfs；
2. preinit 在 `mount vendor` 之后、render_service 启动前执行：
   ```c
   mask_maleoon();   /* bind 0字节文件 -> /usr/vendor/lib64/passthrough/libmaleoon_v300.so */
   /* 可选：同时屏蔽 /usr/vendor/etc/vulkan/icd.d/vulkan_driver_v350.json */
   ```
3. 环境（B0 runner service env 或 init env；若暂时不改 runner，可先不加）：
   `MESA_LOADER_DRIVER_OVERRIDE=swrast`、`GALLIUM_DRIVER=softpipe`、`MESA_DEBUG=1`、
   `MESA_SHADER_CACHE_DIR=/cache/h7-bringup/mesa-cache`、`MESA_LOG_FILE=/cache/h7-bringup/mesa.log`。
4. 启动到 render_service（按当前 H7 bring-up 的进度；samgr 已 M1 通过）。

**期望证据（成功）**：
- hilog/kmsg：
  - `LoadVendorDriver Failed`（或 `Failed to dlopen libEGL_impl.so`）；
  - 随后 `LoadEgl_mesa` 不再 Failed，Mesa 日志显示 driver = `softpipe`/`swrast`（H7 gallium 无 llvmpipe）；
  - render_service **存活 > 20 s**（不出现 AP_S_PANIC / 设备复位）。
- 进程：`render_service` 在 `ps`/`SNAP` 中持续存在；`/proc/<pid>/maps` 可见 `libgallium-25.0.1.so`、`libEGL_mesa.so`（若有 adb/harness 通道）。
- 无内核 panic（`/sys/fs/pstore` 为空）。

**失败解释矩阵**：
| 现象 | 含义 | 下一步 |
|---|---|---|
| 仍 2-6 s 复位，kmsg 无 Mesa 相关日志 | 屏蔽未生效（路径/时序错）或复位原因不在 EGL | 确认 bind 日志 `mask maleoon 0`；确认 vendor 挂载顺序；分析最后一个 kmsg 模块 |
| `LoadEgl_mesa Failed` | Mesa 加载/初始化失败（如 platform 初始化失败） | 加 `EGL_PLATFORM=surfaceless`、`MESA_LOADER_DRIVER_OVERRIDE=swrast`、`GALLIUM_DRIVER=softpipe`；检查 `libgallium-25.0.1.so` 是否在 chroot 内可见 |
| Mesa 起来了但 render_service 仍复位 | 崩溃点已在别处（display HDI/HDF/binder/RS 内部） | 进入 Test 2（加 display VDI）并看 render_service 最后日志 |
| `VendorDriver` 加载失败但无 Mesa 尝试 | 前端策略不是"失败即回退"（可能由属性/配置控制） | 查 `libEGL.so` 的 `const.graphic.*`/系统 json 配置（`Failed to find ... system json config` 字符串提示有 json 配置）；必要时改配置后重试一次 |

**判定**：Test 1 存活 → H7 软件 GL 路径可用，进入 Test 2；失败 → 图形线转"Task-13 自绘 VDI + 最小桌面"，GPU 另排期。

---

## Test 2（在 Test 1 通过后，1 次）：Mesa 软件 GL + DBY display VDI，冲首帧

**镜像改动**（叠加 task-17 注入）：
```
bind /dby-vdi/libdisplay_composer_vdi_impl.z.so  -> /usr/vendor/lib64/libdisplay_composer_vdi_impl.z.so
bind /dby-vdi/libdisplay_buffer_vdi_impl.z.so   -> /usr/vendor/lib64/passthrough/indirect/libdisplay_buffer_vdi_impl.z.so
chmod 0666 /dev/dri/card0
```
+ Test 1 的 Maleoon 屏蔽与 Mesa 环境变量。

**启动顺序**：samgr → hdf_devmgr → composer_host/allocator_host → render_service → foundation/WMS → SceneBoard（按 desktop-chain 里程碑；若 foundation/WMS 尚未打通，先以"render_service 稳定 + 屏上出现 VDI 测试图/首帧"为验收）。

**期望证据**：
- `composer_host` 日志：`load vendor vdi library: libdisplay_composer_vdi_impl.z.so`（我们的库，task-13 字符串）；
- `allocator_host` 日志：无 `CreateDisplayBufferVdi dlsym error`；
- render_service：`bootevent.renderservice.ready=true`（若事件链可用）；无 AP_S_PANIC；
- 物理屏：task-13 VDI 在无客户端 buffer 时回退色条/首帧 —— 先用 `dby_vdi_selftest` 确认 DRM 后，再看 render_service 的 commit 是否覆盖。

**失败解释**：
| 现象 | 含义 | 处理 |
|---|---|---|
| 屏上一直色条 | render_service 未 commit 或 HDI 没走到我们的 VDI | 查 render_service/hilog 首个 HDI 失败调用；确认 composer_host 加载了我们的库 |
| render_service 起来但花屏/黑屏 | 我们的 VDI 只实现首帧子集（无 fence/vsync/合成） | 预期内；先要"有画面"，后续补 VDI |
| 屏上无任何变化、selftest 也失败 | DBY DRM 通路问题（权限/master/驱动） | 退回 `dby_vdi_selftest` 最小环境排查（见 task-17 selftest.md） |

---

## 明确的"不做"清单（避免浪费设备轮次）

1. 不要尝试把 DBY `libEGL_adreno.so`/`libGLESv2_adreno.so`/`gralloc/composer HIDL` bind 到 H7 vendor 路径：
   已由 ELF/NEEDED 证据判定 dlopen/ABI 不可行（`note.android.ident=YES`、bionic `libcutils/liblog/libhidlbase`）。
2. 不要为"DBY vendor 图形库移植"单独烧测试轮次；除非先有 bionic compat sidecar 的完整设计（工程量以周计）。
3. 不要写设备分区；只用 ramdisk 测试镜像 + preinit bind mount。

## 只读设备证据命令（可选，不影响设备）

```powershell
adb devices
adb -s <serial> shell getprop ro.build.flavor           # ohosqssi-user
adb -s <serial> shell getprop ro.hardware.egl           # adreno
adb -s <serial> shell getprop ro.hardware.vulkan        # adreno
adb -s <serial> shell ls -l /vendor/lib64/egl          # Adreno EGL/GLES
adb -s <serial> shell ls -l /vendor/lib64/hw | grep -Ei 'gralloc|mapper|composer'
adb -s <serial> shell /system/bin/linker64 --list /vendor/lib64/egl/libGLESv2_adreno.so
```
> 注意：设备当前有时被 Lead 的 H7 测试占用（adb 会短暂掉线）；本任务拉取数据时设备在跑 4.3，之后曾多次掉线。
> 拉取到的库与清单在 `device-pull/`，可离线复核；不需要重复拉取。
