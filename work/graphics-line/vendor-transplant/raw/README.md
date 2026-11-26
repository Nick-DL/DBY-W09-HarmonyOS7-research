# raw 证据索引

本目录保存 G1 分析的原始证据（从设备只读拉取 / 从本机 H7 donor 只读提取）。

## device-pull/（DBY 4.3 设备只读拉取，设备 DEVICE_SERIAL_REDACTED，HM4.3/Android12）
| 路径 | 内容 |
|---|---|
| `logs/props.txt` | `adb shell getprop` 全量（含 `ro.build.flavor=ohosqssi-user`、`ro.hardware.egl=adreno` 等） |
| `logs/vendor-lib64-ls.txt` | `/vendor/lib64` 全量 `ls -l`（955 项） |
| `logs/system-lib64-ls.txt` | `/system/lib64` 全量 `ls -l` |
| `vendor-egl/egl/` | `libEGL_adreno.so`、`libGLESv1_CM_adreno.so`、`libGLESv2_adreno.so`、`eglSubDriverAndroid.so`、`libq3dtools_*` |
| `vendor-lib64-graphics/` | `libgsl.so`、`libllvm-glnext.so`、`libadreno_utils.so`、`libgralloccore.so`、`libgrallocutils.so`、`libgralloc.qti.so`、`libqdMetaData.so`、`libdisplaydebug.so`、`libgpudataproducer.so`、`libdrm.so` |
| `vendor-hw-graphics/` | `gralloc.kona.so`、`gralloc.default.so`、`android.hardware.graphics.mapper@3.0/4.0-impl-qti-display.so`、`memtrack.kona.so`、`libhwdisplay.default.so`、`huawei hwdisplay/displayengine impl`、`vulkan.adreno.so` |
| `system-lib64/` | Android 框架参考：`libEGL.so`、`libGLESv2/3.so`、`libvulkan.so`、`libgui.so`、`libui.so`、`libnativewindow.so`、`libc.so`、`libm.so`、`libdl.so`、`liblog.so`、`libcutils.so`、`libhardware.so`、`libhidlbase.so`、`libhwbinder.so`、`libbinder.so`、`libion.so`、`libsync.so`、`libdmabufheap.so`、`linker64` 等 |

> 拉取方式：`adb pull`（设备 user build，`adb root` 不可用；`/vendor/lib64` 与 `/system/lib64` 对 shell 可读）。
> **未写设备任何分区、未重启设备**。设备在任务期间多次被 Lead 的 H7 测试占用（adb 掉线），已按可用窗口完成拉取。

## 其他 raw 文件
| 文件 | 内容 |
|---|---|
| `final-evidence.txt` | H7 gallium/llvmpipe/zink 证据、H7 libhvgr 设备节点（`/dev/hvgr0`）、H7 vulkan ICD、DBY bionic 符号证据（最近一次脚本输出） |
| `dby/abi-summary.txt` | DBY 拉取库的 SONAME/NEEDED/`.note.android.ident` 摘要（截断处见 `final-evidence.txt`/设备清单） |
| `h7/abi-summary.txt` | H7 侧 EGL/GLES/Mesa 证据（脚本中途被截断时可能为空；关键行已写入 `notes.md`/`h7-dlopen-map.md`） |
| `dby/props-graphics.txt`、`dby/vendor-listing-graphics.txt` | props/目录清单过滤结果（若存在） |

## 对应的可复跑脚本（`../tools/`）
| 脚本 | 用途 |
|---|---|
| `adb_pull.ps1` | 只读拉取 DBY vendor/system 图形库与清单（需要设备可用） |
| `h7_graphics_list.sh` | H7 system/vendor 图形库清单 |
| `h7_egl_abi.sh` | H7 libEGL/GLES/impl/render_service 的 ELF/字符串证据 |
| `h7_mesa_detail.sh` | H7 Mesa/gallium/EGL wrapper 细节 |
| `h7_chain.sh` | H7 chipsetsdk/passthrough impl + maleoon 设备节点 + DBY bionic 证据 |
| `abi_compare.sh` / `final_evidence.sh` / `last_data.sh` | 汇总对比/最终证据 |
| `fw_probe.sh` | DBY 4.3 固件镜像探测（super.img 为 Android sparse；eng/recovery_vendor 为 bootimg/AVB 容器） |

## 备注
- DBY 4.3 固件镜像目录 `D:\MatePad11\DBY_W09_HarmonyOS_4.3_GMS_By_WQSQW\images\`：`super.img` 7.1 GB Android **sparse**（可 unsparse 后 lpunpack 提取 vendor，但本任务已有设备拉取，未做 7GB 解包）。
- H7 donor 路径：`/var/tmp/w10sys/system`、`/var/tmp/w10mnt-vendor`、`/var/tmp/w10mnt-chip_prod`。
