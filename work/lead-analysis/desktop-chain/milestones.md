# H7 进桌面：分阶段验收（P0–P6）

原则：**每个阶段只改一个变量**；每阶段有"通过证据/失败停止条件/回退动作"；不把"进程存在"当"功能可用"，桌面阶段必须看到物理屏帧或 scanout 自证。
总预算 ~30 次实机测试，建议分配：P0 5 次、P1 5 次、P2a/P2b 5 次、P3 5 次、P4 5 次、P5 5 次（含 2–3 次余量做回归）。

观测命令模板（在 H7 用户态/调试 shell 中执行；具体入口按 lead 当前 H7 调试通道）：
```sh
ps -A -o PID,PPID,USER,ARGS | grep -E 'init|samgr|foundation|render_service|appspawn|composer_host|allocator_host|sceneboard|bootanimation|multimodalinput'
param get bootevent.samgr.ready
param get bootevent.hdf_devmgr.ready
param get bootevent.renderservice.ready
param get bootevent.bms.main.bundles.ready
param get bootevent.appfwk.ready
param get bootevent.wms.ready
param get bootevent.launcher.ready
param get bootevent.boot.completed
hidumper -ls
hidumper -s 401        # bms
hidumper -s 4606       # wms
hidumper -s 4607       # screen_session_manager
hidumper -s 180        # abilityms
dmesg | grep -aE 'ServiceStart|ServiceReap|init:|bootevent'
hilog -x | grep -E 'Samgr|Samgr|bms|wms|render|Sceneboard|AppSpawn'
ls -l /dev | grep -E 'hdf|dri|kgsl|fb|dma|ion'
cat /proc/net/unix | grep -E 'AppSpawn|samgr|hdf|display'
```

---

## P0：init 阶段机与 BOOT 服务 fork

**目标**：证明 PID1 H7 init 的 job 序列可推进到 BOOT 类服务 fork，不要求任何服务长期存活。

**被测变更**：只保留最小 cfg 集（init.cfg + samgr_standard + appspawn + hdf_devmgr + graphic + foundation + 必要依赖），其余 cfg 逐步加入（A/B 对照）。

**通过证据（任一进程 + 对应日志）**：
- kmsg：`ServiceStart started info samgr(pid ...)`、`ServiceStart started info appspawn(pid ...)`（至少 samgr）；无 `ServiceStart pathArgs invalid samgr`；
- `ps` 见 `samgr` 常驻 ≥10 s（ppid=1）；
- `param get bootevent.samgr.ready` = `true`；
- `hdf_devmgr` 如果失败，仅记录、不判 P0 失败（见 P1）。

**失败停止条件**：init 自身 panic/重启；`/proc/1` 消失；连续 2 次同一 `ServiceStart invalid:<name>`。
**回退**：删掉新增 cfg，回到上一最小集；导出 kmsg/hilog。

---

## P1：HDF 用户态框架与显示 host

**目标**：`hdf_devmgr` 常驻；HDF host 能加载 driver；`display_composer_service`/`allocator_service` 可被发现。

**前置**：DBY 内核无 HDF 内核节点（已核实运行配置/4.0 源码无 HDF）→ 先做"用户态 HDF 是否可行"实验。

**通过证据**：
- `ps` 见 `hdf_devmgr`；
- kmsg/hdf 日志：`start hdf device manager`、无致命错误；记录是否报 "get hdf manager node is null"（若是，说明依赖内核 HDF，需要决定 shim 还是替代方案）；
- `ps` 见 `composer_host` / `allocator_host`（HDF host fork 成功）；
- `hidumper -ls` 或 HDF 服务查询能看到 `display_composer_service`（或 host 日志中的 service 注册成功）；
- 若自定义 VDI 尚未就绪，允许 host fork 后因 VDI 加载失败退出——但必须看到 **host 加载 driver 到 VDI 加载失败** 的明确日志边界。

**失败停止条件**：hdf_devmgr 直接无法启动且无用户态 fallback 路径；host 连续崩溃。
**回退**：停用 host cfg（或用空 host 配置），先做 P2a 的 stub composer。

---

## P2a：render_service 起 + stub display（可先不出画面）

**目标**：让 render_service/窗口系统不因"没有可用 display HDI"而卡死；证明 RS 进程模型、binder/HDI 客户端可用。

**做法（二选一/递进）**：
1. **stub composer/buffer VDI**：实现最小 HDI（GetDisplaySupportedModes 返回 DBY 面板模 1600×2560、Commit 返回 0、无真正 scanout），让 RS/WMS 能完成初始化；
2. 直接上自定义 DRM composer VDI（见 P2b）。

**通过证据**：
- `ps` 见 `render_service` 常驻；无崩溃循环；
- `param get bootevent.renderservice.ready` = `true`；
- RS 日志：display composer 连接成功、vblank 线程启动（stub 也要模拟 vsync）。

**失败停止条件**：RS 因 HDI 缺失无限重试/崩溃；`bootevent.renderservice.ready` 始终 false。
**回退**：stub → 检查 HDI 接口版本（H7 是 1.4/1.5/2.x），对照 `libdisplay_composer_proxy_*` 版本实现。

---

## P2b：自定义 display composer/buffer VDI（物理屏链路打通）

**目标**：把 H7 render_service 的合成结果通过 DBY 的 `/dev/dri/card0`（DRM/KMS atomic，优先）或 `/dev/graphics/fb0`（备选）真正送上屏；不要求桌面内容，先要求"能画出可控图案并上屏"。

**必须替换的原厂件**：
- `vendor/lib64/libdisplay_composer_vdi_impl.z.so`（原厂依赖 Kirin DPU 节点 `/dev/dpu_cmdlist`、`/dev/gfx_builtin`、`/dev/gfx_dp`、`/dev/graphics/dpu_res`、`/dev/lcd_cdm` 等，DBY 无这些）；
- `vendor/lib64/passthrough/indirect/libdisplay_buffer_vdi_impl.z.so`（原厂依赖 `/dev/system_heap2` + Huawei gralloc；DBY 用 DRM dumb/ION）。

**参考源码**（task-1 已归档）：
- `work/refs/samsung/SM-G986N-Rom-Space/patches/harmonyos6/display/composer_y2q/`（DRM/KMS composer，含 drm_device/crtc/plane/connector、atomic commit、vsync）；
- `work/refs/samsung/SM-G986N-Rom-Space/patches/harmonyos6/display/y2q_buffer_vdi.cpp`（DRM dumb buffer + PRIME）；
- `work/refs/hmos2sweet/hmos2sweet/src/display/composer`（上游 composer 原始实现）、`src/display/buffer/sweet_buffer_vdi.cpp`；
- `work/mesa-reference/`（freedreno GLES 库，DBY 上已验证 FD650 离屏）。

**通过证据**：
- 物理屏出现自定义图案/首帧（照片或 scanout 像素自证）；
- `drmModeAtomicCommit` 无错误日志；帧计数/vsync 增长；
- `param get bootevent.renderservice.ready` = true；bootanimation 若启用能看到 boot 动画帧。

**失败停止条件**：DRM atomic 报 EINVAL/权限（DRM master）、KGSL/dma-buf 导入失败、持续黑屏且无 commit 日志。
**回退**：回 fb0 直写；或先只做"RS 客户端合成→读回→CPU 写 fb0"的慢路径（能上屏，性能后补）。

---

## P3：foundation（AppFwk/BMS/AMS）

**目标**：`sa_main foundation.json` 常驻且关键 SA 注册成功，bundle 服务就绪。

**通过证据**：
- `ps` 见 `foundation`；`hidumper -ls | grep -E '401|4606|4607|180|501'`（或 `hidumper -s 401` 等）；
- `param get bootevent.bms.main.bundles.ready` = `true`；
- `param get bootevent.appfwk.ready` = `true`（可能晚于 bms）；
- `bm dump -a | grep sceneboard` 能找到 `com.ohos.sceneboard`；
- 无反复 `foundation` 重启（bootfail/ServiceReap）。

**失败停止条件**：foundation 反复启动/退出（critical 重启循环）；SA 注册失败且依赖缺失（记录是哪个 SA、哪个 HDI）。
**回退**：只加载 foundation.json 必需 SA 子集（可用 profile 裁剪），逐 SA 加回。

---

## P4：WMS / ScreenSessionManager

**目标**：窗口管理就绪，屏幕会话管理可用。

**通过证据**：
- `param get bootevent.wms.ready` = `true`；
- `hidumper -s 4606`、`hidumper -s 4607` 有输出，无 crash；
- 日志出现 window/screen session 初始化、display 连接成功（含自定义 composer 的 mode 列表 1600×2560）；
- `bootevent.lockscreen.*`/`bootevent.launcher.*` 尚未 true（正常，等 SceneBoard）。

**失败停止条件**：WMS 因 display composer 能力不足崩溃（例如 GetDisplaySupportedModes/SetDisplayMode 返回不支持）；记录具体 HDI 调用。
**回退**：补全自定义 VDI 的 HDI 能力（模式、vsync、背光、电源状态）；或临时裁剪 WMS 需求。

---

## P5：SceneBoard（launcher）进程出现

**目标**：`com.ohos.sceneboard` 被 appspawn/AMS 拉起并完成首帧绘制（可先离屏/屏幕上）。

**通过证据**：
- `ps -A | grep com.ohos.sceneboard`；
- `param get bootevent.launcher.ready` = `true`（SceneBoard 自报）；
- `hidumper -s 4606` 的 window 列表出现 SceneBoard 窗口；`aa dump` 显示 ability 栈；
- 兜底命令成功：`aa start -b com.ohos.sceneboard -a com.ohos.sceneboard.MainAbility` 返回 "start ability successfully."；
- 失败时看 hilog：AppSpawn、bms 加载 HAP、沙箱（/data 空间）、权限（139 个 requestPermissions 需要权限服务）。

**失败停止条件**：appspawn 无法 fork（sandbox/权限/空间不足）；SceneBoard 反复 crash（HAP ABI/资源缺失）；AMS 拒绝启动（权限/SELinux）。
**回退**：先 `aa start` 验证；用 `hilog`/tombstone 拿 crash 原因；必要时用 `bm dump -n com.ohos.sceneboard` 检查 bundle 完整性。

---

## P6：首帧上屏（桌面可见）

**目标**：物理屏出现 SceneBoard 桌面（图标/壁纸/状态栏任一可见），可持续 ≥60 s 不崩。

**通过证据**：
- 物理屏截图/照片；或自定义 composer 的 scanout 像素 dump（参考 Samsung A29 的 64 字节黑块统计法）；
- `bootevent.launcher.ready=true` 且进程稳定；
- （可选）`bootevent.boot.completed=true`、`param get init.sceneboard.finish`；
- `dmesg | grep -i 'page fault'` 无 KGSL 致命错误；无 init 重启。

**失败停止条件**：花屏/黑屏但有 commit（缓存一致性/格式问题）；RS/SceneBoard 崩溃循环；60 s 内重启。
**回退**：保留 P5 环境（能起进程），把显示 VDI 回退到 stub/fb0 慢路径做对照；按 Samsung A29 的 msm_gem flush 补丁思路排查 64 字节对齐黑段。

---

## 附：每阶段通用采集包（每次实机测试固定导出）

1. `/proc/cmdline`
2. `dmesg` 全文（或 `/dev/kmsg` 转储）
3. `ps -A -o PID,PPID,USER,ARGS`
4. `param get bootevent.*`（批量）与关键 param（`bootevent.boot.completed`、`init.sceneboard.finish`、`persist.*`）
5. `hidumper -ls` + 关键 SA dump
6. `/proc/net/unix` 的 socket 列表
7. `ls -l /dev`（hdf/dri/kgsl/fb/dma/ion）
8. 物理屏照片 / scanout dump
9. 若崩溃：`/sys/fs/pstore`、`/data/log/faultlog`、tombstone
