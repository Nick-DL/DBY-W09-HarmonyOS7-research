# H7 进桌面：服务清单表（checklist）

说明：`start-mode` 缺省=NORMAL（NORMAL 在 `post-init` 触发的 `early-fs…boot` 全部 job 之后由 init 自动 start）；`boot`=init job 后立即启动；`condition`=只在被 job/param 显式 `start` 时启动；`ondemand:true`=socket 激活、不直接 fork。
`bootevent` 列是 init 预注册事件（服务自身需要 fire；init 在全部事件 fire 后置 `bootevent.boot.completed=true`）。
"失败原因类别"：**P**=path/exec（可执行不存在、ELF 依赖缺失、secon/setuid）、**U**=uid/gid/权限、**C**=cfg/JSON 字段或 import、**D**=依赖服务/设备节点/param 未就绪、**S**=SELinux、**K**=内核接口缺失。

## A. 必备最小链（缺一不可进桌面）

| # | 阶段 | 服务/进程 | cfg | 启动方式 | 关键依赖（节点/socket/param/其他） | 就绪/观测标识 | 失败类别 |
|---|---|---|---|---|---|---|---|
| 1 | pre-init | `ueventd` | system/ueventd.cfg | condition + ondemand(init job 显式 `start ueventd`) | `/dev/ueventd`? `/proc`、`/sys` | 进程 ueventd；`/dev` 节点渐出现 | P/C/K |
| 2 | pre-init | `watchdog_service` | system/watchdog.cfg | condition（init job `start`） | `/dev/watchdog`、`/system/bin/watchdog_service` | 进程 watchdog_service；boot_detector 日志 | P/K |
| 3 | pre-init | `hilogd` | system/hilogd.cfg | condition（pre-init `start hilogd`） | `/dev/socket/hilogInput`? `/data/service/el0/hilog` | 进程 hilogd；`hilog` 可连通 | P/U |
| 4 | early-boot | `accesstoken_service` | system/access_token.cfg | condition（job early-boot `start`） | `/dev/access_token_id`（内核 access token 驱动）、`/system/etc/access_token.json` | 进程 accesstoken_service；`/dev/access_token_id` 可打开 | P/K |
| 5 | init 后（BOOT） | `samgr` | system/samgr_standard.cfg | **boot** | `/system/bin/samgr`、`/dev/kmsg`、gid `samgr/system/readproc/data_reserve`、`/data/samgr` | 进程 samgr；`param get bootevent.samgr.ready=true` | P/U/S |
| 6 | init 后（BOOT） | `hdf_devmgr` | system/hdf_devmgr.cfg | **boot** | HDF 用户态/内核节点（`/dev/dev_mgr`、`/dev/hdf_kevent`，`hdf_pnp`）、`.hcb` | 进程 hdf_devmgr；`bootevent.hdf_devmgr.ready=true`；kmsg "start hdf device manager" | P/K |
| 7 | init 后（BOOT） | `appspawn` | system/appspawn.cfg | **boot** | socket `AppSpawn`（AF_LOCAL）、`/dev/pids` cgroup、`/dev/access_token_id`、sandbox json | 进程 appspawn；`bootevent.appspawn.started=true`；socket 文件 `/dev/socket/AppSpawn`? | P/U/C/K |
| 8 | init 后（BOOT） | `param_watcher` | system/param_watcher.cfg | **boot** | `/system/bin/sa_main`、`/system/profile/param_watcher.json` | 进程 param_watcher；`bootevent.param_watcher.started=true` | P/U |
| 9 | init 后（BOOT） | `hiview` | system/hiview.cfg | **boot** | `/data/log`、`/dev/kmsg` | 进程 hiview（可选，不挡桌面） | P |
| 10 | init 后（BOOT） | `storage_daemon` / `storage_manager` | system/storage_daemon.cfg / storage_manager.cfg | boot | `/data` 已挂载、EROFS 供体、ext4/f2fs 工具；vold-like | 进程；`/data` 可写；`bootevent` 无（非桌面阻断但影响 launcher 数据） | P/U/K |
| 11 | init 后（BOOT） | `appspawndf` | sys_prod WKI-W10/appspawndf.cfg | boot | 同上 appspawn | 进程 | P |
| 12 | post-fs-data | `multimodalinput` | system/multimodalinput.cfg | condition（post-fs-data job `start`） | `/dev/hdf_input_host`、`/dev/hdf_input_event1..6`（HDF input host）、gid input/tp_host/lcd_host/sensor_host | 进程 multimodalinput；输入事件可用（桌面显示不依赖，操作依赖） | P/K/D |
| 13 | post-init 后（NORMAL） | `foundation`（sa_main） | system/foundation.cfg | **normal（缺省）** | `/system/bin/sa_main` + `/system/profile/foundation.json`；`/dev/access_token_id`；binder；`/data/service/el1/public/*` | 进程 `foundation`；后续 SA 就绪事件见 B 节 | P/U/K |
| 14 | post-init 后（NORMAL） | `render_service` | system/graphic.cfg | **normal** | display buffer/composer HDI（HDF service）、`/dev/dma_heap` 或 ION/DRM、KGSL、`/data/service/el0/render_service`、gid composer_host/dev_dma_heap/tp_host | 进程 render_service；`bootevent.renderservice.ready=true` | P/K/D |
| 15 | post-init 后（NORMAL） | `bootanimation` | system/bootanimation.cfg | normal（once） | render_service 的 HDI、`bootevent.bms.main.bundles.ready`、`bootevent.lockscreen.authstate.ready`、`bootevent.renderservice.ready` | 进程 bootanimation；`bootevent.bootanimation.started/finished` | P/K/D |
| 16 | post-init 后（NORMAL） | `composer_host` | chip_prod/hdf_devhost/composer_host.cfg | normal | `/vendor/bin/hdf_devhost`、hcb `libdisplay_composer_driver_1.0.z.so`、VDI impl、libhdf_ipc_adapter | 进程 composer_host；HDF `display_composer_service` 可查询 | P/K/D |
| 17 | post-init 后（NORMAL） | `allocator_host` | chip_prod/hdf_devhost/allocator_host.cfg | normal | `liballocator_driver_1.0.z.so`、buffer VDI、`/dev/dma_heap`/ION | 进程 allocator_host；HDI buffer service 可用 | P/K/D |
| 18 | post-init 后（NORMAL） | `lcd_host`/`tp_host`/`sensor_host` | chip_prod/hdf_devhost/*.cfg | normal | `/sys/class/graphics/fb0/*`、`/sys/touchscreen/*`、传感器节点 | 进程；可选（lcd_host 对亮度/背光有用） | P/K/D |
| 19 | 运行期 | **launcher：`com.ohos.sceneboard`** | `/system/app/SceneBoard/SceneBoard.hap` | appspawn 子进程（AMS 拉起，推断）；兜底 `aa start -b com.ohos.sceneboard -a com.ohos.sceneboard.MainAbility` | AMS(180)/BMS(401)/WMS(4606)、bundle 预置、`/data`、`appspawn` socket、渲染（RS） | 进程 `com.ohos.sceneboard`；`bootevent.launcher.ready=true`（SceneBoard 自报）；window 首帧 | P/D/S |

## B. foundation 进程内的 SA（由 `/system/profile/foundation.json` 定义）

| SA id | lib | bootphase | run-on-create | depend | 作用/就绪观测 |
|---|---|---|---|---|---|
| 401 | libbms.z.so | CoreStartPhase | true | 3503 | Bundle Manager；fire `bootevent.bms.main.bundles.ready`；`bm dump -a`、`hidumper -s 401` |
| 4606 | libwms.z.so | CoreStartPhase | true | — | Window Manager；fire `bootevent.wms.ready`；`hidumper -s 4606` |
| 4607 | libscreen_session_manager.z.so | CoreStartPhase | true | — | Screen Session Manager；`hidumper -s 4607` |
| 180 | libabilityms.z.so | （默认） | true | — | Ability Manager；`hidumper -s 180`；launcher 启动发起者 |
| 501 | libappms.z.so | （默认） | true | — | App Manager（进程/启动管理） |
| 403 | libfms.z.so | （默认） | true | — | Form Manager（可选） |
| 3503 | —（bms 依赖） | — | — | — | bms 依赖的 SA（在 profile 其他条目，按需确认） |
| 其它 | librender_service*/libcomposer 等 | — | — | — | render/composer 客户端库是独立进程/库，不是 foundation SA |

> 说明：`render_service` 是独立 init 服务（非 foundation SA）；`composer_host/allocator_host` 是 HDF host 进程；WMS/AMS/BMS 在 foundation 进程内（sa_main）。

## C. 条件/可选服务（不阻塞桌面，但影响判定与日志）

| 服务 | cfg | 启动条件 | 用途 |
|---|---|---|---|
| `display_engine_service` | system/display_engine_service.cfg | normal | 显示引擎（Huawei 特有，DBY 上可能失败；不阻塞桌面） |
| `bootdetector` | system/boot_detector.cfg | `bootevent.boot.completed=true` 或 `init.sceneboard.finish=true` | 启动后才记录 bootfail；桌面验证阶段可观测 |
| `audio_server`/`batterycare_service`/`powermgr` 等 | 各自 cfg | `bootevent.boot.completed=true` 之后 | 不阻塞桌面 |
| `resource_schedule_service`/`memmgrservice` | 各自 cfg | post-fs-data | 影响流畅度/内存，不阻塞首帧 |
| `hdf_ext_devmgr` | system/hdf_ext_devmgr.cfg | ondemand | 扩展 HDF 管理，可选 |

## D. 每个服务的通用排错模板

1. `ps -A -o pid,ppid,user,args | grep <svc>`（是否存在、uid 是否正确、ppid 是否为 1）
2. `param get bootevent.<svc>`（若定义了事件）
3. kmsg/hilog grep：`ServiceStart started info <svc>(pid` / `ServiceStart invalid` / `ServiceStart pathArgs invalid` / `ServiceReap`
4. 直接手工运行：`/system/bin/<binary> ...`（在 chroot 内），看 stderr/退出码；对 sa_main 用 `sa_main /system/profile/xxx.json`
5. `hidumper -s <SA id>`、`hidumper -ls`（列出 SA）
6. 依赖检查：`ls -l <path>`；`test -r/-x`；`param get <dep>`；`ls -l /dev/<node>`；`cat /proc/net/unix | grep <socket>`
