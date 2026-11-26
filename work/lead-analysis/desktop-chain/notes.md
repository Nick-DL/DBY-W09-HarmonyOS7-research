# H7 从 init 到桌面：最小服务链与里程碑（P2 研究笔记）

- 任务：task-9（revision 2），产出目录 `work/lead-analysis/desktop-chain/`
- 日期：2026-11-08
- 供体：WKI-W10 平板 H7，解包树 `/var/tmp/w10sys`（system）、`/var/tmp/w10mnt-vendor`、`/var/tmp/w10mnt-chip_prod`、`/var/tmp/w10mnt-sys_prod`（WSL Ubuntu root 可读）
- 范围：**纯离线分析**。没有连接/重启实机，没有修改 `work/boot-image` 或供体树。本轮新增文件全部在 `work/lead-analysis/desktop-chain/`。
- 证据分级：**[一手-供体]** = 从供体 cfg/JSON/二进制/param 实际读取；**[一手-源码]** = 本机 `work/openharmony-init-reference`（OH init 源码）对照语义；**[推断]** = 未在 H7/实机验证。

---

## 0. 一句话版最小链

**PID1 `/bin/init --second-stage` → 跑 pre-init/init job → 启动 BOOT 类服务（`samgr`、`hdf_devmgr`、`appspawn`、`param_watcher`、`hiview`、`storage_daemon/storage_manager`、`appspawndf`…）→ `post-init` job 依次触发 `early-fs→fs→post-fs→late-fs→post-fs-data→firmware_mounts_complete→early-boot→boot`（其中 `post-fs-data` 拉起 `multimodalinput`，`post-fs` 拉起 `storage_daemon`）→ 启动 NORMAL 类服务（`foundation`、`render_service`、`bootanimation`、`hdf_devhost` 派生出的 `composer_host/allocator_host/lcd_host/tp_host` 等）→ foundation 进程内按 SA profile 启动 `bms(401)→wms(4606)→screen_session_manager(4607)→abilityms(180)→appms(501)…` → appspawn 拉起 launcher 应用 `com.ohos.sceneboard`（`com.ohos.sceneboard.MainAbility`）→ 桌面首帧**通过自定义 display composer/buffer VDI 走到 DBY 的 msm DRM/fb0**。**

到达"桌面可见"最少需要（不含文件系统/内核 prerequisites）：

```
samgr(就绪) + hdf_devmgr + hdf 显示 host(composer/allocator) + render_service(就绪)
+ foundation{bms(401), wms(4606), screen_session_manager(4607), abilityms(180), appms(501), fms(403)}
+ appspawn + SceneBoard(com.ohos.sceneboard)
+ 显示后端（H7 原厂 VDI 依赖 Kirin DPU → 必须换成 DBY 专用 VDI）
```

启动动画不是桌面必要条件；`bootevent.boot.completed=true` 是"所有注册 bootevent 都就绪"的聚合结果（见 §3.3），桌面可能早于它出现。

---

## 1. 关键结论（先看这 7 条）

1. **launcher = `com.ohos.sceneboard`**（`/system/app/SceneBoard/SceneBoard.hap`，103,307,926 B），mainElement=`com.ohos.sceneboard.MainAbility`；桌面进程由 `appspawn` 拉起（appspawn 子进程名预期为 `com.ohos.sceneboard`）。手动兜底启动命令：`aa start -b com.ohos.sceneboard -a com.ohos.sceneboard.MainAbility`。`aa`/`bm`/`hidumper`/`param`/`hilog` 均在 `/system/bin`。
2. **SceneBoard 自己会上报 `bootevent.launcher.ready` 和 `bootevent.lockscreen.ready`**（在 `SceneBoard.hap` 的 `ets/modules.abc` 里 grep 到这两个字符串），不是由 init/foundation 主动设置；`bootevent.wms.ready`/`appfwk.ready`/`bms.main.bundles.ready` 则各自由 WMS/AppFwk/BMS 触发（参数已在 `/system/etc/param/{wms,appfwk,bms}.para` 预置为 `false`）。
3. **init 的配置语义**（与 OH init 源码一致）：`start-mode` 缺省是 **NORMAL**；`start-mode:"boot"` 在 `init` job 之后、`post-init` 触发之前启动；`"condition"` 由 `start` 命令或 param 条件 job 触发；`ondemand:true` 走 socket 激活。`post-init` job 在 `/system/etc/init.cfg` 中一次性 `trigger early-fs fs post-fs late-fs post-fs-data firmware_mounts_complete early-boot boot`；NORMAL 类服务在这串 job 之后才启动。
4. **H7 原厂显示合成器 VDI 在 DBY 上不可直接用**：`vendor/lib64/libdisplay_composer_vdi_impl.z.so` 强依赖 Kirin DPU 节点 `/dev/dpu_cmdlist`、`/dev/gfx_builtin`、`/dev/gfx_dp`、`/dev/graphics/dpu_res`、`/dev/lcd_cdm`、`/dev/graphics/fb0` 和 `/sys/class/graphics/fb0/{brightness,vsync_event,comp_frame_index,dfr_target_frame_rate,max_brightness}`；`libdisplay_buffer_vdi_impl.z.so`（passthrough）还使用 `/dev/system_heap2` + `libdrm_gralloc`。DBY 4.19.157 HM4.3 内核是 Qualcomm msm_drm/fb0 + KGSL，**没有这些节点** → 显示链必须替换 `libdisplay_composer_vdi_impl.z.so` 与 `libdisplay_buffer_vdi_impl.z.so`（可复用 task-1 归档的 hmos2sweet/Samsung 合成器与 buffer VDI 思路），再让 `composer_host/allocator_host` 的 HDF driver 加载我们的库。
5. **HDF 的"内核部分"缺失不必然是死路**：DBY 运行内核配置与 4.0 源码均无 `CONFIG_HDF*`/HDF 驱动（kernel.config 零命中；4.0 git 树仅 `acerhdf.c`），但 H7 的显示 HDF host 加载的是**用户态 driver/VDI**；参考项目（Samsung H6 / hmos2sweet）也是在一颗不含 HDF 的 Android 4.19/4.14 内核上跑起 OH 显示/HDF host 的。**需要实测确认 `hdf_devmgr` 在无内核 HDF 节点时能否只做用户态管理**（观测 `/dev/dev_mgr`、`/dev/hdf_kevent`、kmsg 中 `hdf_devmgr` 的 "get hdf manager node is null" 等）。
6. **当前 SERVICE_ATTR_INVALID 的可疑点已有明确清单**：init 字符串表能把该错误定位到"可执行文件 stat 失败（pathArgs invalid）/ uid&gid 名称解析失败或 gid 数量非法/同时声明 critical+ondemand/start-mode 非法/服务已被标记 invalid"。供体的 `/system/etc/{passwd,group}` 齐全（`samgr:x:5555`、`readproc:3009`、`data_reserve:1065`、`graphics:1003`、`composer_host:3036` 等都在），lead 自定义 cfg 里 `h7test` 用的 `uid=samgr` + gid 列表均可解析 → 优先怀疑 **chroot/overlay 内 `/system/bin/samgr` 的 stat/执行**、**cfg 的 import/字段**、以及 **`LD_PRELOAD reboot_trap.so/kick_pid1.so` 对 init 自身或 fork 的影响**，而不是 passwd/group 缺失。
7. **测试预算映射建议（~30 次）**：Boot 服务与 init 稳定 ≈5 次；HDF devmgr 与显示 host ≈5 次；render_service + 自定义 VDI 首帧无桌面 ≈5 次；foundation SA（bms/wms/ams/appms）≈5 次；SceneBoard + 首帧 ≈5 次；剩余 5 次留作抖动/回归。**关键路径是第 4 点的显示 VDI，不是 launcher。**

---

## 2. 证据与语义基础

### 2.1 供体文件结构（一手）

- `/var/tmp/w10sys` 是 **system 分区根**：`bin -> /system/bin`、`etc -> /system/etc`、`init -> /system/bin/init`；因此 `/etc/passwd` 实际是 `/system/etc/passwd`（424 行），`/system/etc/group` 429 行。
- 服务配置：`/system/etc/init/*.cfg`（285 个）+ 顶层 `/system/etc/init.cfg`（10,553 B，job 编排）；`init.cfg` 的 `import` 还引入 `/etc/init.usb.cfg`、`/etc/init.usb.configfs.cfg`、`/vendor/etc/init.${ohos.boot.hardware}.cfg`。
- 设备相关 init：`/vendor/etc/init/*.cfg`（49 个，含 `displayengine.cfg`/`lcdscreen.cfg`/`touchscreen.cfg`/`init.gpu.cfg`）；`/chip_prod/etc/init/hdf_devhost.cfg`（import 40 个 host cfg）；`/sys_prod/variant/hw_oem/WKI-W10/etc/init/appspawndf.cfg`。
- SA profile：`/system/profile/foundation.json`（234 个 profile 之一），列出 foundation 进程内 SA 的 id/lib/`bootphase`/`depend`。
- 参数预置：`/system/etc/param/*.para`（`appfwk.para` 里 `bootevent.appfwk.ready=false`；`bms.para` 里 `bootevent.bms.main.bundles.ready = false`、`persist.bms.data.preload = true`；`wms.para` 里 `bootevent.wms.ready=false`、`bootevent.wms.fullscreen.ready=false`；`bootanimation.para` 里 `bootevent.bootanimation.ready=false`）。

### 2.2 init 启动语义（一手-源码对照）

来源：`work/openharmony-init-reference`（OH init 源码）：
- `services/init/init_service_manager.c:663-668`：`service->startMode = START_MODE_NORMAL` 是缺省；JSON `start-mode` 映射 `condition/boot/normal`。
- `services/init/standard/init.c` `PostInitTriggers()`：
  ```
  PostTrigger("pre-init"); PostTrigger("init");
  TriggerServices(START_MODE_BOOT);
  PostTrigger("post-init");
  TriggerServices(START_MODE_NORMAL);
  ```
- `TriggerServices`：遍历所有服务；`onDemand` 服务建 socket 不直接 fork；其余生成 `start <name>` 命令。**即：BOOT 类在 init job 后启动；NORMAL 类在 post-init（含 early-fs…boot 全部 trigger）之后启动；CONDITION 类只由 `start` 命令/param job 触发。**
- 顶层 `init.cfg` 的 `post-init` job：`trigger early-fs; trigger fs; trigger post-fs; trigger late-fs; trigger post-fs-data; trigger firmware_mounts_complete; trigger early-boot; trigger boot`。
- `bootevent` 语义（`services/modules/bootevent/bootevent.c`）：每个服务的 `"bootevents"` 是**预留事件名**；服务 fork 后记录 fork 时间；事件由服务自身通过 init 的 `bootevent <name>` 命令 fire；全部注册事件 fire 后 init 置 `bootevent.boot.completed=true`。`unset_bootevent` 用于 restart job 复位。

### 2.3 供体 cfg 中的关键事实（一手-供体）

| 事实 | 出处 |
|---|---|
| `samgr`：`start-mode:"boot"`，`bootevents:"bootevent.samgr.ready"`，`uid samgr` | `/system/etc/init/samgr_standard.cfg` |
| `hdf_devmgr`：`start-mode:"boot"`，`bootevent.hdf_devmgr.ready` | `/system/etc/init/hdf_devmgr.cfg` |
| `appspawn`：`start-mode:"boot"`，`bootevent.appspawn.started`，socket `AppSpawn`，uid root | `/system/etc/init/appspawn.cfg` |
| `param_watcher`：`start-mode:"boot"`，`bootevent.param_watcher.started` | `/system/etc/init/param_watcher.cfg` |
| `render_service`：**无 start-mode（=NORMAL）**，`bootevents:["bootevent.renderservice.ready"]`，uid graphics，gid 含 `composer_host`/`dev_dma_heap`/`tp_host` | `/system/etc/init/graphic.cfg` |
| `foundation`：**无 start-mode（=NORMAL）**，`bootevents=[bms.main.bundles.ready, appfwk.ready, lockscreen.ready, launcher.ready, wms.ready]`，`path=["/system/bin/sa_main","/system/profile/foundation.json"]` | `/system/etc/init/foundation.cfg` |
| `bootanimation`：**无 start-mode（=NORMAL）**，`once:1`，uid graphics，bootevents started/finished | `/system/etc/init/bootanimation.cfg` |
| `multimodalinput`：`start-mode:"condition"`，由 `post-fs-data` job `start multimodalinput`；uid input；gid input/tp_host/lcd_host/sensor_host/consumerir_host | `/system/etc/init/multimodalinput.cfg` |
| 显示 HDF host：`composer_host`(`hdf_devhost -i 12 -n composer_host -p -8 -s 2`)、`allocator_host`(-i 11)、`lcd_host`(-i 13)、`tp_host`(-i 14)、`sensor_host`(-i 4)；**均无 start-mode（=NORMAL）** | `/chip_prod/etc/init/hdf_devhost/*.cfg` |
| hdf host 的驱动加载表：`composer_host → libdisplay_composer_driver_1.0.z.so → display_composer_service`；`allocator_host → liballocator_driver_1.0.z.so`；`lcd_host → libhwdisplay_driver.z.so`；`tp_host → libtp_driver.z.so` | `/chip_prod/etc/hdfconfig/hdf_default.hcb` |
| `hdf_peripheral.cfg` pre-init/post-fs-data 会 chown `/dev/dev_mgr`、`/dev/hdf_kevent`、`/dev/hdf_input_host`、`/dev/hdf_input_event1..6`、`/dev/hdf_disp`、`/sys/class/graphics/fb0/*`、`/sys/touchscreen/*` 等 | `/system/etc/init/hdf_peripheral.cfg`、`/vendor/etc/init/{lcdscreen,touchscreen}.cfg` |
| foundation SA：`401=bms(libbms.z.so,CoreStartPhase,depend 3503)`、`4606=wms(libwms.z.so,CoreStartPhase)`、`4607=screen_session_manager(libscreen_session_manager.z.so,CoreStartPhase)`、`180=abilityms(libabilityms.z.so)`、`501=appms(libappms.z.so)`、`403=fms(libfms.z.so)` | `/system/profile/foundation.json` |
| SceneBoard：bundle `com.ohos.sceneboard`，mainElement `com.ohos.sceneboard.MainAbility`，`/system/app/SceneBoard`，`install_list.json` 条目 `{"app_dir":"/system/app/SceneBoard","removable":false}` | `SceneBoard.hap` 的 `module.json`、`/system/etc/app/install_list.json` |

### 2.4 显示/图形链条（一手-供体，关键）

`vendor/lib64/libdisplay_composer_vdi_impl.z.so` 内字符串（节选）：
```
/dev/dpu_cmdlist  /dev/gfx_builtin  /dev/gfx_dp  /dev/gfx_offline
/dev/graphics/dpu_res  /dev/graphics/fb0  /dev/lcd_cdm
/sys/class/graphics/fb0/brightness  /vsync_enable  /vsync_event  /comp_frame_index
/sys/class/graphics/fb0/dfr_target_frame_rate  /max_brightness
/sys/class/gfx_builtin/gfx_builtin/*  /sys/class/gfx_dp/gfx_dp/*
/sys/class/devfreq/ddrfreq/ddr_bandwidth
```
`vendor/lib64/passthrough/indirect/libdisplay_buffer_vdi_impl.z.so` 字符串含 `/dev/system_heap2`、`/vendor/lib64/passthrough/indirect/libdrm_gralloc.z.so`，符号 `gralloc::GrallocManager`/`GrallocMapper`（Huawei gralloc）。
→ 这是 **Kirin/Huawei 自研 DPU + gralloc** 路径；DBY 的 HM4.3 内核是 msm_drm（`ae00000.qcom,mdss_mdp` msm_drm/baseline 已确认 `/dev/dri/card0`+`renderD128` 同属该驱动）+ KGSL（`/dev/kgsl-3d0`）。因此：
- **必须替换 composer VDI**：新 VDI 走 DBY 的 `/dev/dri/card0`（DRM/KMS atomic）或 `/dev/graphics/fb0`（备选），buffer 用 DRM dumb/ION（不依赖 `/dev/system_heap2`），渲染仍由 Mesa freedreno/KGSL 共享 dma-buf。
- HDF 侧只需要保留 `libdisplay_composer_driver_1.0.z.so`（HDF driver 壳）并让它的 VDI 加载指向**我们的库**（同 SONAME/bind-mount 覆盖，或替换 vendor 文件），`composer_host.cfg` 的启动参数不需要改。
- `allocator_host` 同理：`liballocator_driver_1.0.z.so` + 我们的 buffer VDI。
- 参考实现：task-1 报告归档 `work/refs/hmos2sweet/.../src/display/composer+composer_y2q`、`work/refs/samsung/.../patches/harmonyos6/display/*`（含 DRM/KMS composer 与 buffer VDI 源码）。

---

## 3. 逐项交付说明

### 3.1 服务清单表

见 `service-chain-table.md`（含每个服务的 cfg 来源、启动方式、依赖、就绪标识、失败原因类别）。

### 3.2 启动顺序

见 `boot-order.md`（init job 顺序 + BOOT/NORMAL 类分批 + 每阶段实际会 fork 的进程清单 + 预期时序）。

### 3.3 就绪标识与 boot.completed 聚合

- **bootevent 全集（供体 19 个）**：`samgr.ready`、`hdf_devmgr.ready`、`appspawn.started`、`param_watcher.started`、`bootanimation.started/finished`、`renderservice.ready`、`bms.main.bundles.ready`、`appfwk.ready`、`wms.ready`、`lockscreen.ready`、`launcher.ready`、`account.ready`、`avsessionservice.ready`、`concurrentTaskService.ready`、`huksService.ready`、`netmanager.ready`、`netsysnative.ready`、`powermgr.ready`。
- `bootevent.boot.completed` 由 init 的 bootevent 模块在**所有已注册事件**都 fire 后置 true（一手-源码），因此它天然是"全系统健康"的聚合指标，不是桌面出现的前置条件。
- 桌面链上关心的顺序（**推断**，来自 SA/服务语义与消费关系）：
  `samgr.ready → hdf_devmgr.ready → appspawn.started → renderservice.ready → bms.main.bundles.ready → appfwk.ready → wms.ready → launcher.ready（SceneBoard 自己 fire）→ lockscreen.ready → boot.completed`。
- **观测**：`param get bootevent.<name>`；`hidumper -s <SA id>`（bms 401 / wms 4606 / screen_session 4607 / ams 180 / appms 501）；`bm dump -a | grep sceneboard`；`aa dump`；`ps -A | grep -E "samgr|foundation|render_service|appspawn|com.ohos.sceneboard|composer_host|allocator_host"`。

### 3.4 分阶段验收（P0–P6）

见 `milestones.md`。摘要：
- **P0 init 阶段机**：pre-init/init 跑通、BOOT 服务 fork；
- **P1 HDF**：`hdf_devmgr` 常驻、`composer_host/allocator_host` fork、`display_composer_service` 可被查询；
- **P2 render**：`render_service` 常驻且 `bootevent.renderservice.ready=true`，能连上 display composer（自定义 VDI 生效）；
- **P3 foundation**：`sa_main foundation` 常驻，`bootevent.bms.main.bundles.ready=true`、`bootevent.appfwk.ready=true`，`bm dump -a` 可见 SceneBoard；
- **P4 WMS**：`bootevent.wms.ready=true`，`hidumper -s 4606` 有输出，`screen_session_manager` 正常；
- **P5 launcher**：`com.ohos.sceneboard` 进程出现，`bootevent.launcher.ready=true`，window 日志出现；可 `aa start` 兜底；
- **P6 首帧上屏**：物理屏幕出现桌面帧（自定义 VDI 的 scanout 自证像素），`bootevent.boot.completed=true`（若未全事件就绪可接受以 launcher.ready 为验收）。

### 3.5 SERVICE_ATTR_INVALID 排查（针对当前阻塞）

init 二进制字符串表（`strings /system/bin/init`，一手）与 OH init 源码给出的错误路径：
| kmsg/hilog 行 | 含义 | 检查 |
|---|---|---|
| `ServiceStart pathArgs invalid, please check <svc>,<path>` | `stat(argv[0])` 失败（可执行文件不存在/路径错） | 在 chroot 后 `ls -l <path>`、`test -x`；注意 overlay 的 /system 挂载点 |
| `ServiceStart pathArgs is NULL` | `path` 为空 | cfg 的 `path` 数组 |
| `Service %s with invalid gid configuration` | gid 列表非法/无法解析 | 对照 `/system/etc/group`；gid 数量上限 |
| `SetOwner invalid uid/gid` / `Failed to get uid/gid for service` | uid/gid 名字查不到 | `/system/etc/passwd`、`/system/etc/group` 是否在 chroot 内可见、`/etc` 符号链接是否指向可用的 `/system/etc` |
| `Service : %s is invalid which has both critical and ondemand attribute` | 同时 critical + ondemand | 去掉其一（**lead 已 strip critical**，但要确认 overlay 生效） |
| `Invalid stage value` / `Failed to parse json file` | cfg 字段/JSON 非法 | 检查覆盖写入的 init.cfg/h7bringup.cfg |
| `ServiceStart invalid:<name>` / `ServiceReap error invalid service` | 服务之前已被标记 INVALID | 先修复首次失败原因 |

**本轮实测核对（一手-供体）**：`samgr`、`foundation`、`hdf_devmgr`、`composer_host`、`allocator_host`、`tp_host`、`lcd_host`、`sensor_host`、`paramwatcher`、`graphics`、`input` 的 uid 与全部关键 gid（`readproc` 3009、`data_reserve` 1065、`dev_dma_heap` 3070、`uhdf_driver` 3066 等）在 `/system/etc/{passwd,group}` 中都存在 → **passwd/group 不是当前 SERVICE_ATTR_INVALID 的根因**。优先检查：
1. `h7test/h7test2` 在 chroot 内 `/system/bin/samgr` 的 `stat` 是否成功（overlay 挂载顺序/upper 覆盖、`/system` 是否在 `/usr` 下正确可见）；
2. init 解析到的 cfg 是否包含 lead 覆盖后的版本（`/system/etc/init/h7bringup.cfg` 是否真的写入 overlay upper，且 init 的 cfg 扫描路径没有命中 tmpfs 遮蔽）；
3. `critical+ondemand` 组合与 `start-mode` 值（尤其 strip critical 的脚本是否处理了 `"critical"` 数组/字符串两种写法）；
4. `LD_PRELOAD`（`reboot_trap.so`、`kick_pid1.so`）是否让 init 的 fork/exec 行为异常（可先去掉 LD_PRELOAD 做对照）；
5. `secon` 与 SELinux：DBY 内核+H7 用户态的 SELinux 策略是否加载（`getenforce`/`/sys/fs/selinux`），`u:r:samgr:s0` 是否存在；若策略不是 H7 的，`setcon` 失败也会让 start 失败（但通常报 setcon 错误，不一定是 attr）。

### 3.6 与当前 H7 init 推进的衔接建议

- 先做一个**最小 A/B 对照**：不加载全部 cfg，只加载 `init.cfg` + `samgr_standard.cfg` + `appspawn.cfg` + `graphic.cfg` + `foundation.cfg`（+ 必要的 `hdf_devmgr.cfg`），确认 BOOT 服务能 fork，再逐组加 cfg。
- 每次测试固定采集：`/proc/cmdline`、`dmesg`/`kmsg`、`ps -A`、`param get` 关键事件、`hidumper -s` 结果、`/cache` 日志。
- 在显示 VDI 未就绪前，render_service 可能起但 "display composer service 连不上"；此时不要判定 render_service 里程碑失败，应记录其等待/重试行为。
- 桌面验收用**物理屏像素**（自定义 VDI 自绘/自证）而不是仅"进程存在"。

---

## 4. 风险与未验证项

| # | 未验证 | 影响 | 验证方式 |
|---|---|---|---|
| 1 | H7 原厂 display/buffer VDI 在 DBY 上具体失败点 | 决定换 VDI 的工作量 | 先在 H7 用户态 chroot 内跑 `composer_host`，kmsg/hilog 看它打开哪个节点失败 |
| 2 | 无内核 HDF 时 `hdf_devmgr` 是否只做用户态管理 | HDF host 能否加载驱动 | `hdf_devmgr` kmsg；`/dev/dev_mgr`、`/dev/hdf_kevent` 存在性 |
| 3 | WMS/AppFwk/BMS 触发事件的顺序与前置条件 | P3/P4 判定 | 逐 SA `hidumper` + bootevent 参数 |
| 4 | SceneBoard 的启动触发者（AMS 内部 home ability 逻辑） | 是否需手动 `aa start` | `aa start` 兜底 + AMS hilog 关键字 |
| 5 | H7 init 与 OH init 参考实现的差异（H7 可能新增字段/命令） | 配置语义 | H7 init strings/行为对照；先最小 cfg |
| 6 | DBY 上 SELinux/`secon` 与 H7 策略的一致性 | 服务被拒 | `getenforce`、init 日志、逐服务 `setcon` 报错 |

---

## 5. 产出文件导航

- `notes.md`：本文件
- `service-chain-table.md`：服务清单表（可直接当 checklist）
- `boot-order.md`：启动顺序与阶段
- `milestones.md`：P0–P6 验收与观测证据/停止条件
- `evidence-index.md`：一手证据索引（供体路径、源码行、脚本、raw 分析文件）
- `raw/`：解析产物（`donor-init-inventory.json`、`chain-queries-console.txt`、`focused-analysis.txt`、`display-launcher-detail.txt`、`sa-cli-extract.txt`、`launcher-bootevent-refs.txt` 等）
- `tools/`：可复跑脚本（`donor_cfg_scan.py` 等；全部只读供体树）
