# H7 启动顺序（init job 图与分批）

依据：供体 `/system/etc/init.cfg` + 各 cfg（一手-供体）与 OH init 源码 `PostInitTriggers/TriggerServices`（一手-源码，`work/openharmony-init-reference`）。
H7 init 可能在此基础上有差异（未实测），但 cfg 结构与上电后的实际日志可对照验证。

## 1. init job 图（供体 init.cfg 实际内容）

```
pre-init
  ├─ start ueventd
  ├─ start watchdog_service
  ├─ mkdir /data; mount_fstab_sp /vendor/etc/fstab.${hardware}; restorecon /data
  ├─ mkdir /data/service/el0/...; load_access_token_id; mount configfs ...
  └─ trigger init-hitrace
init
  ├─ mksandbox system/chipset
  ├─ 大量 write /proc/sys/...、setrlimit、symlink
  └─ ifup lo / chown 等
post-init
  ├─ trigger early-fs
  ├─ trigger fs
  ├─ trigger post-fs
  ├─ trigger late-fs
  ├─ trigger post-fs-data
  ├─ trigger firmware_mounts_complete
  ├─ trigger early-boot
  └─ trigger boot
```

init 的 `PostInitTriggers()` 执行顺序（源码）：

```
PostTrigger(pre-init) → PostTrigger(init)
  → TriggerServices(START_MODE_BOOT)     ← 所有 "start-mode":"boot" 服务 fork
  → PostTrigger(post-init)               ← 上面 8 个 trigger 依次执行
  → TriggerServices(START_MODE_NORMAL)   ← 所有缺省(NORMAL)且非 ondemand 服务 fork
```

## 2. 各阶段会启动/发生什么

### S0 pre-init（最早）
- `ueventd`（condition，init 显式 start；ondemand 属性也在）
- `watchdog_service`（condition，init 显式 start）
- `hilogd`（condition，pre-init job 中显式 start；**最早可用的用户态日志**）
- 设备节点开始出现（ueventd）；`access_token_id` 加载/权限设置；configfs 挂载；`/data` 挂载与 restorecon。

### S1 init job 后（BOOT 类自动启动；**当前 lead 的 h7test/h7test2 就在这里**）
一批 `start-mode:"boot"` 服务，包含（供体 scan 结果节选）：
```
samgr               hdf_devmgr          appspawn            appspawndf
param_watcher       hiview              storage_daemon      storage_manager
nativespawn         cjappspawn          device_activate_service
voip_call_manager   interactRpmb(依赖 vendor) ...
```
判定 "init 阶段机跑通" 的最低证据：
- kmsg `ServiceStart started info samgr(pid ...)`；
- `/proc` 中出现 `samgr`；`bootevent.samgr.ready=true`；
- 若 `hdf_devmgr` 无节点导致失败，会看到它退出/`ServiceReap`，但 **samgr/appspawn 仍应起**（不要因 hdf_devmgr 失败而判定 init 失败）。

### S2 post-fs / post-fs-data / early-boot（由 post-init trigger 推进）
在 post-init 触发的 job 序列中，显式 `start` 的服务（全部列出，来自 cfg 扫描）：
| job | 服务的显式 start |
|---|---|
| early-fs | `cadaemon`、`teecd`（vendor） |
| fs | （通常由分区触发，无服务） |
| post-fs | `storage_daemon`（见其 cfg 定义于 post-fs）、`wifi_hal_service` |
| post-fs-data | `accessibility`、`audio_server`、`concurrent_task_service`、`deviceauth_service`、`dlp_credential_service_sa`、`healthsport_services`、`huks_service`、`intell_voice_service`、`memmgrservice`、`multimodalinput`、`resource_schedule_executor`、`resource_schedule_service`、`wireless_hid_accessory_manager_ability`、`ddr_inspect`、`hiaiserver`、`hinetmanager` … |
| late-fs | `bms_event`（vendor） |
| early-boot | `accesstoken_service`、`netmanager`、`telephony_sa`、`theme_manager_service`、`wallpaper_service` |
| boot | `file_monitor_service`、`msdp`、`push_manager_service`、`quickfix_engine`、`time_service`、`rgm_engine`、`interactRpmb` … |
| post-init | 只有 mkdir/chmod（如 mksandbox 相关） |

> 对于"桌面最小化"，S2 里真正与本链相关的是：`storage_daemon`（/data）、`accesstoken_service`（token）、`multimodalinput`（可延后）、其它均可先失败。

### S3 post-init 之后（NORMAL 类自动启动）
缺省 NORMAL 且非 ondemand 的服务，重点：
```
foundation        (sa_main foundation.json)
render_service    (graphic.cfg)
bootanimation     (once)
composer_host / allocator_host / lcd_host / tp_host / sensor_host ...（chip_prod hdf host，NORMAL）
display_engine_service（system，NORMAL；DBY 上可能失败）
compatibility_config_center（NORMAL）
```
> 注意 NORMAL 类是一次性 TriggerServices 批量 fork，**没有依赖排序**；render_service 可能早于 composer_host 启动并在 HDI 连接处等待/重试。因此判定 render_service 里程碑要看进程存活 + 后续 bootevent，而不是单看 fork 顺序。

### S4 foundation 进程内部（SA 启动）
`sa_main /system/profile/foundation.json` 按 profile 启动 SA：`bms(401, CoreStartPhase, depend 3503)`、`wms(4606, CoreStartPhase)`、`screen_session_manager(4607, CoreStartPhase)`、`abilityms(180)`、`appms(501)`、`fms(403)`…。
每个 SA 通过 SAMGR 注册；`bms` 就绪后 fire `bootevent.bms.main.bundles.ready`；AppFwk 就绪后 fire `bootevent.appfwk.ready`；WMS 就绪后 fire `bootevent.wms.ready`（参数已在 `.para` 预置 false）。

### S5 launcher
- SceneBoard = `com.ohos.sceneboard`，mainElement `com.ohos.sceneboard.MainAbility`；
- 由 AppSpawn fork（appspawn 子进程）；由 AMS 发起（推断：H7 AMS 在 AppFwk/BMS 就绪后启动 home ability；**未在源码层核实**）；
- SceneBoard 起来后自己 fire `bootevent.launcher.ready` / `bootevent.lockscreen.ready`（HAP 内字符串证据）；
- 兜底：`aa start -b com.ohos.sceneboard -a com.ohos.sceneboard.MainAbility`。
- `bootevent.boot.completed` 在所有注册事件 fire 后由 init 置 true；`bootdetector` 等服务在此后启动；SceneBoard 完成首帧后还会置 param `init.sceneboard.finish=true`（`boot_detector.cfg` 里作为 boot.completed 的替代条件出现）。

## 3. 期望时间线（参考量级，非承诺）

| 时刻（上电后） | 事件 |
|---|---|
| 0–2 s | 内核启动、init 第一/二阶段、`/data` 挂载 |
| 2–10 s | pre-init/init jobs；ueventd/watchdog/hilogd |
| 10–20 s | BOOT 类服务 fork（samgr、hdf_devmgr、appspawn…） |
| 20–40 s | post-init trigger 序列；post-fs-data 服务（含 multimodalinput、storage） |
| 40–60 s | NORMAL 类服务（foundation、render_service、bootanimation、hdf hosts） |
| 60–120 s | foundation SA 就绪（bms/wms/ams/appms）、事件 fire |
| 120 s+ | SceneBoard 进程、window、首帧（依赖显示 VDI） |

> 实际 dev 板上 H7 冷启动可能更慢；用 `param get` 事件时间戳（bootevent 模块会在 hilog/param 里记录）做准确测量。

## 4. 顺序上的硬依赖（推断但风险很高）

```
ueventd/hilogd  →  samgr  →  foundation(SAs)
                  ↘ appspawn → SceneBoard
render_service ← display composer HDI（composer_host + custom VDI） + buffer allocator HDI（allocator_host + custom VDI）+ dma-buf/KGSL
WMS(4606) ← render_service（窗口/合成客户端）  [推断]
SceneBoard ← AMS(180) + BMS(401) + WMS(4606) + appspawn + render_service  [推断]
```
