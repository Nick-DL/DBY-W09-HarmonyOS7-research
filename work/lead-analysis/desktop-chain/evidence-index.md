# 证据索引（task-9）

全部为**离线只读**证据。供体树（WSL Ubuntu root）：
- `/var/tmp/w10sys` = system 分区根（`etc->/system/etc`、`bin->/system/bin`、`init->/system/bin/init`）
- `/var/tmp/w10mnt-vendor` = vendor
- `/var/tmp/w10mnt-chip_prod` = chip_prod（HDF host cfg/hcb 在此）
- `/var/tmp/w10mnt-sys_prod` = sys_prod（`variant/hw_oem/WKI-W10/etc/init/appspawndf.cfg`）

## 1. 供体一手文件（关键）

| 主题 | 路径 | 关键内容 |
|---|---|---|
| init job 编排 | `/system/etc/init.cfg` | `pre-init`/`init`/`post-init`（触发 early-fs…boot）；`import` 列表 |
| samgr | `/system/etc/init/samgr_standard.cfg` | `start-mode:"boot"`、`bootevent.samgr.ready`、uid/gid |
| HDF devmgr | `/system/etc/init/hdf_devmgr.cfg` | `start-mode:"boot"`、`bootevent.hdf_devmgr.ready` |
| appspawn | `/system/etc/init/appspawn.cfg` | `start-mode:"boot"`、`bootevent.appspawn.started`、AppSpawn socket |
| param watcher | `/system/etc/init/param_watcher.cfg` | `start-mode:"boot"`、`bootevent.param_watcher.started` |
| render_service | `/system/etc/init/graphic.cfg` | 无 start-mode（NORMAL）、`bootevent.renderservice.ready`、uid graphics、gid 列表 |
| foundation | `/system/etc/init/foundation.cfg` | 无 start-mode、5 个 bootevent、`sa_main foundation.json`、restart job 的 unset_bootevent |
| bootanimation | `/system/etc/init/bootanimation.cfg` | once、uid graphics、started/finished |
| multimodalinput | `/system/etc/init/multimodalinput.cfg` | `start-mode:"condition"`、post-fs-data 显式 start、uid/gid |
| HDF peripheral | `/system/etc/init/hdf_peripheral.cfg` | pre-init chown `/dev/hdf_input_host`、`/dev/dev_mgr`、`/dev/hdf_kevent` 等 |
| HDF host cfgs | `/chip_prod/etc/init/hdf_devhost.cfg` + `hdf_devhost/*.cfg` | composer_host(-i12)/allocator_host(-i11)/lcd_host(-i13)/tp_host(-i14)/sensor_host(-i4) |
| HDF 驱动绑定表 | `/chip_prod/etc/hdfconfig/hdf_default.hcb` | composer→`libdisplay_composer_driver_1.0.z.so`、allocator→`liballocator_driver_1.0.z.so`、display_composer_service 等 |
| HDF PnP | `/system/etc/hdfconfig/hdf_pnp.cfg` | uevent 驱动加载规则 |
| vendor 显示 cfg | `/vendor/etc/init/lcdscreen.cfg` | `wait /sys/class/graphics/fb0/`；fb0 下 lcd_model/sleep/power 等 sysfs 大量 chown |
| vendor 触摸 cfg | `/vendor/etc/init/touchscreen.cfg` | `/dev/thp*`、`/dev/input_mt_wrapper*`、`/sys/touchscreen/*`、`/proc/touchscreen/*` |
| vendor 显示引擎 | `/vendor/etc/init/displayengine.cfg` | `mkdir /data/vendor/display 0770 composer_host graphics` |
| 参数预置 | `/system/etc/param/{appfwk,bms,wms,bootanimation}.para` | `bootevent.*.ready=false`、`persist.bms.data.preload=true` |
| foundation SA profile | `/system/profile/foundation.json` | 401 bms / 4606 wms / 4607 screen_session_manager / 180 abilityms / 501 appms / 403 fms 的 lib/bootphase/depend |
| 启动器 bundle | `/system/app/SceneBoard/SceneBoard.hap` | `module.json`：bundleName `com.ohos.sceneboard`、mainElement `com.ohos.sceneboard.MainAbility`、139 权限、24 dependencies |
| 预装清单 | `/system/etc/app/install_list.json` | `{"app_dir":"/system/app/SceneBoard","removable":false}` |
| 用户组 | `/system/etc/passwd`（424 行）、`/system/etc/group`（429 行） | samgr 5555、foundation 5523、system 1000、input 6696、graphics 1003、hdf_devmgr 3044、composer_host 3036、allocator_host 3041、tp_host 5000、lcd_host 5200、sensor_host 3033、paramwatcher 1101；group: readproc 3009、data_reserve 1065、dev_dma_heap 3070、uhdf_driver 3066、oeminfo_nvme_server 5004、dev_memory 3071、dev_lcd_backlight 3072 |
| 显示 composer VDI | `/vendor/lib64/libdisplay_composer_vdi_impl.z.so` | 需要 Kirin DPU 节点 `/dev/dpu_cmdlist`、`/dev/gfx_builtin`、`/dev/gfx_dp`、`/dev/graphics/dpu_res`、`/dev/graphics/fb0`、`/dev/lcd_cdm`；fb0 sysfs vsync/brightness 等 |
| 显示 buffer VDI | `/vendor/lib64/passthrough/indirect/libdisplay_buffer_vdi_impl.z.so` | `/dev/system_heap2`、`libdrm_gralloc.z.so`（Huawei gralloc） |
| HDF 显示 driver 壳 | `/vendor/lib64/libdisplay_composer_driver_1.0.z.so`、`libdisplay_composer_stub_*.z.so`、`libdisplay_composer_service_1.5.z.so` | 加载 VDI、提供 HDI 服务 |
| 工具 | `/system/bin/{init,samgr,sa_main,appspawn,render_service,aa,bm,param,hidumper,hilog}` | 手动验证与观测 |

## 2. OH init 源码对照（本机 `work/openharmony-init-reference`）

| 结论 | 文件:行 |
|---|---|
| `start-mode` 缺省 NORMAL；映射 condition/boot/normal | `services/init/init_service_manager.c:653-668` |
| 启动分发：pre-init/init → BOOT → post-init → NORMAL | `services/init/standard/init.c:361`（`TriggerServices`）、`:441-448`（`PostInitTriggers`） |
| ondemand 服务建 socket 不直接 fork | 同上 `TriggerServices` |
| SERVICE_ATTR_INVALID 定义与触发点 | `services/init/include/init_service.h:41`；`services/init/init_common_service.c:794/802/1041/1071`（`IsServiceInvalid`：stat(pathArgs) 失败/标记 invalid）；`services/init/standard/init_cmds.c:448`（flags 初值） |
| bootevent 注册/fire/`boot.completed` 聚合、`unset_bootevent` | `services/modules/bootevent/bootevent.c`（`AddServiceBootEvent`、`DoBootEventCmd`、`DoUnsetBootEventCmd`、`SetServiceBootEventFork`） |

## 3. 本轮解析产物（`work/lead-analysis/desktop-chain/raw/`）

| 文件 | 内容 |
|---|---|
| `donor-init-inventory.json` | 336 个 cfg 的解析结果：302 services、522 jobs、19 bootevents、foundation SA profile |
| `chain-queries-console.txt` | bootevent 定义/使用、按 start-mode 分类的服务、关键服务字段、foundation SA 全列表 |
| `focused-analysis.txt` | init.cfg job 图、trigger 列表、boot/condition 模式服务、关键 cfg 原文、selected 二进制 bootevent 字符串 |
| `display-launcher-detail.txt` | HDF host cfg 原文、各 lib 的 bootevent 字符串、launcher/ability 相关 cfg 字段、param 文件 |
| `sa-cli-extract.txt` | foundation SA id/lib/phase/depend；`aa` CLI 用法字符串；SceneBoard HAP 关键字符串命中；render/wms/mmi profile 概要 |
| `launcher-bootevent-refs.txt` | 供体全树 grep 到的 launcher/SceneBoard/bootevent 引用（含 HAP 内 `bootevent.launcher.ready`/`lockscreen.ready` 证据来自 `/tmp/sbhap/ets/modules.abc`） |

## 4. 复跑脚本（`work/lead-analysis/desktop-chain/tools/`）

| 脚本 | 作用 |
|---|---|
| `donor_cfg_scan.py` | 扫描供体所有 init cfg（system/vendor/chip_prod/sys_prod），输出 inventory JSON |
| `chain_queries.py` | 从 inventory 生成 bootevent/服务/job/SA 汇总 |
| `focused_analysis.py` | init job 图、start-mode 分布、关键 cfg 原文、二进制字符串 |
| `display_launcher_detail.py` | HDF host cfg、bootevent 生产者、launcher 相关字段、param 文件 |
| `find_launcher_logic.py` | 全树搜 launcher/bootevent/priv_app.bootevents 关键字符串 |
| `sa_cli_extract.py` | SA id/CLI/HAP 字符串/第三方 profile |
| `check_passwd_group.sh` | 核对关键 uid/gid 是否存在（已确认全部存在） |
| `hdf_passwd_check.sh` | HDF 文件/节点/内核配置检查 |
| `display_vdi_check.sh` | composer/buffer VDI 依赖节点与 lib 依赖检查 |

## 5. 本地其他可复用证据

- task-1 报告 `outputs/research/reference-ports-analysis.md`：显示/图形参考实现（Samsung SM-G986N 的 `composer_y2q`、`y2q_buffer_vdi.cpp`；hmos2sweet 的 composer/buffer；anyhmos 的 DRM composer + Turnip）；
- `work/refs/` 下已归档的上述源码（可直接作为 DBY 自定义 VDI 的起点）；
- `outputs/baseline-20261107/kernel.config`：DBY 运行内核 4.19.157（无 HDF 配置，msm_drm/KGSL/ION/fb0）；
- `work/dby4-kernel-reference`：DBY 4.0 内核源码（无 HDF 驱动；techpack display/msm；kgsl）。

## 6. 限制与未覆盖

- 本轮未连接实机、未运行任何 H7 二进制；所有结论来自静态分析，P0–P6 的时序与失败点必须实机验证。
- H7 init 可能与 OH init 源码存在版本差异（H7 新增字段/命令）；以实机 kmsg 为准。
- SceneBoard 的"由 AMS 自动拉起"是推断；`aa start` 兜底命令有 CLI 字符串支持。
- `priv_app.bootevents` 文件在供体中未找到（init 支持该机制，但 H7 W10 包内暂无该文件，不影响本链）。
- 供体 HAP 内的 `.abc` 只做了字符串级证据（未反编译逻辑）。
