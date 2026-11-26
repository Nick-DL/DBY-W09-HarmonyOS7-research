# 最小服务启动清单 + 每步验证方法

配套 `design.md` §5/§6。本文件是可直接执行的 checklist：每个阶段列出
**服务定义（来自供体 cfg，机器可读表见 `data/h7-service-tables.json`）**、
**启动前准备**、**观测证据**、**失败分类**。

> 说明：所有路径都相对于 chroot 后的 H7 根（现 preinit 的 `/usr`）。
> 所有 uid/gid 均来自供体 `/system/etc/passwd|group`（已核对，见 `scripts/donor-survey.txt` §17）。
> `caps` 写成供体 cfg 原始值，实现时映射为 `CAP_*` 数字（如 SYS_NICE=23）。
> 未列出的字段（permission/permission_acls/kernel_permission）是 **access token 权限声明**，
> 由 init 在 fork 前写入 token，**M0–M5 阶段可以跳过**（服务会在无权限时降级/打日志，不会因此崩）。

---

## 0. 通用启动前准备（每个服务 fork 前都执行）

1. 确认 `/dev/unix/socket` 存在（0777/0771 均可，H7 服务只按绝对路径 connect）。
2. 按 cfg 创建并 bind 该服务的所有 socket（`/dev/unix/socket/<name>`），
   设置 `chmod`/`chown`，fork 前 `setenv("OHOS_SOCKET_<name>", "<fd>")` 并清 CLOEXEC。
3. 打开 `file` 字段声明的文件（如 samgr 的 `/dev/kmsg rd`）并准备 dup 给子进程。
4. 子进程：`setsid()` → stdio→`/dev/kmsg`/`/dev/null` → `chdir("/")` →
   `setgroups` → `setgid` → `setuid` → caps（`PR_SET_KEEPCAPS` 非 root 时）→ `execv`。
5. fork 成功后父进程：记录 pid、写 `startup.service.ctl.<name>=2`、
   若 `writepid` 路径存在则写入 pid、注册 SIGCHLD 重启状态机。
6. 每次 fork/exec 结果写 `/cache/h7-bringup/runner.log` 与 `/dev/kmsg`：
   `[MINIRUN] start <name> pid=<pid> ret=<exec 前错误码>`。

> **B0 与 B1 的差别只在这套准备由谁执行**：B0 是伴跑 runner（H7 init 仍是 PID1，
> param/bootevent 由 H7 init 提供）；B1 是 mini-init 自己执行（param 由 B1a/B1b 提供）。

---

## 1. 阶段 P0：ueventd（设备节点）

| 项 | 值 |
|---|---|
| cfg | `/system/etc/init/ueventd.cfg`（system 根，start-mode=condition，由 init.cfg 的 pre-init job 拉） |
| path/argv | `/system/bin/ueventd` |
| uid:gid | `ueventd:ueventd`（1004:1004） |
| caps | `DAC_OVERRIDE, MKNOD, CHOWN, FOWNER, CAP_SETGID` |
| socket | `name=ueventd, family=AF_NETLINK, type=SOCK_DGRAM, protocol=NETLINK_KOBJECT_UEVENT, perms 0660, uid system, gid system, options: PASSCRED/RCVBUFFORCE/CLOEXEC/NONBLOCK` |
| bootevent | 无 |
| 启动前准备 | 创建 netlink socket 并 bind；设置 `OHOS_SOCKET_ueventd=<fd>`；`/dev` tmpfs 已挂（preinit） |
| 就绪判据 | 进程存活 ≥1s；`/dev/.ueventd_trigger_done` 出现（H7 ueventd 完成触发后创建）；`/dev/block/by-name/*`、`/dev/input/*` 开始出现 |
| 观测 | `ls -l /dev | head`；`/proc/<pid>/fd` 含 netlink socket；kmsg 无 ueventd 崩溃 |
| 失败分类 | A：netlink socket 无法创建（内核配置）→ 检查 `CONFIG_NET`/AF_NETLINK；B：`/dev` 不可写 → 挂载问题 |
| 备注 | preinit 已硬编码创建 H7 启动必需节点，ueventd 失败**不应**阻塞 M1；但 HDF/输入后续需要它，必须在 P2 前修好 |

---

## 2. 阶段 P1：samgr（第一个硬里程碑）

| 项 | 值 |
|---|---|
| cfg | `/system/etc/init/samgr_standard.cfg` |
| path/argv | `/system/bin/samgr` |
| uid:gid | `samgr: samgr,system,readproc,data_reserve`（5555；gid 1000/3009/1065） |
| caps | 无（保持 root 组补组即可） |
| socket | 无（binder 通信） |
| file | `/dev/kmsg rd 0660 root system`（父进程打开 dup 给子进程） |
| writepid | `/dev/memcg/perf_sensitive/cgroup.procs`（DBY 上大概率不存在→跳过） |
| bootevent | `bootevent.samgr.ready`（samgr 自己通过 param 写 true） |
| 启动前准备 | `/data/samgr 0740 samgr:samgr`（供体 samgr cfg 的 early-fs job）；`/dev/binder` 可 open（preinit 已建 + binderfs 已验证 fd=3）；param 服务可用 |
| 就绪判据（三选二） | ① 进程存活 ≥2s；② `/proc/<pid>/fd` 出现 `/dev/binder`（binder open 成功）；③ param `bootevent.samgr.ready=true` |
| 观测 | `cat /proc/<pid>/status | grep -E 'Uid|Gid|Cap'`；`ls -l /proc/<pid>/fd`；`param get bootevent.samgr.ready`；hilog.bin 中 samgr 的 SA 注册日志 |
| 失败分类 | A：binder 打不开/EPERM → binderfs 挂载或内核 binder 配置；A：param 不可用 → init/param 守护问题；B：samgr 自身启动即退出 → 看 hilog 首 30 行（可能是 libc/namespace/权限） |
| 备注 | 这一步成功 = 备用路线可行性成立（绕开 SERVICE_ATTR_INVALID 有实证） |

---

## 3. 阶段 P2：HDF 设备管理（+ 显示 composer 主机）

### 3.1 hdf_devmgr

| 项 | 值 |
|---|---|
| cfg | `/system/etc/init/hdf_devmgr.cfg`（start-mode=boot） |
| path/argv | `/system/bin/hdf_devmgr` |
| uid:gid | `hdf_devmgr: hdf_devmgr,readproc,uhdf_driver,data_reserve`（3044） |
| caps | 无 |
| writepid | `/dev/memcg/perf_sensitive/cgroup.procs`（跳过） |
| bootevent | `bootevent.hdf_devmgr.ready` |
| 启动前准备 | `/vendor/etc/hdfconfig`、`/system/etc/hdfconfig`、`/chip_prod/etc/hdfconfig` 可见（preinit 已挂）；`/vendor/modules` 内 HDF 驱动 .hcb（chip_prod 提供 `hdf_default.hcb`）；HDF 需要的 `/dev` 节点由 ueventd 建 |
| 就绪判据 | 进程存活；param `bootevent.hdf_devmgr.ready=true`；`/dev/hdf` 相关节点出现；hilog 有 HDF host 加载日志 |
| 失败分类 | B：HDF 驱动（Kirin 芯片外设）在 DBY 内核上加载失败——**预期内**，不阻塞 M4（foundation 的 BMS 启动不依赖全部 HDF 驱动，但 WMS 需要显示 HDI，见 3.3） |

### 3.2 hdf_ext_devmgr（可选，ondemand）

- cfg `/system/etc/init/hdf_ext_devmgr.cfg`，path `/system/bin/sa_main /system/profile/hdf_ext_devmgr.json`，
  uid `hdf_ext_devmgr`，ondemand=true。M5 前可不启；若 foundation 报 HDF 扩展缺失再启。

### 3.3 composer_host / allocator_host（图形栈关键，DBY 需替换）

| 项 | composer_host | allocator_host |
|---|---|---|
| cfg | `/chip_prod/etc/init/hdf_devhost/composer_host.cfg` | `/chip_prod/etc/init/hdf_devhost/allocator_host.cfg` |
| path/argv | `/vendor/bin/hdf_devhost -i 12 -n composer_host -p -8 -s 2` | `/vendor/bin/hdf_devhost -i 11 -n allocator_host` |
| uid:gid | `composer_host: composer_host,graphics,dev_dma_heap,dev_memory,dev_lcd_backlight,oeminfo_nvme_server` | `allocator_host: allocator_host,graphics,dev_dma_heap` |
| caps | `SYS_NICE, DAC_OVERRIDE, DAC_READ_SEARCH` | `DAC_OVERRIDE, DAC_READ_SEARCH` |
| bootevent | 无（composer_host 会写 `bootevent.composer_host.ready`） | 无 |
| 启动前准备 | `/dev/dma_heap`（DBY 内核当前无 dma_heap，task-7 给方案）、`/dev/mali0`（DBY 无，Kirin 外设） |
| 就绪判据 | 进程存活 + `bootevent.composer_host.ready=true` |
| 风险 | **H7 的 composer VDI 是 Kirin 显示引擎实现（`libdisplay_composer_vdi_impl.z.so`），DBY 是 msm_drm。直接把 H7 composer_host 起在 DBY 上大概率失败/黑屏。** 这是图形栈工作流的输入，M2 阶段把它标记为"可失败"，不阻塞 M4 |

---

## 4. 阶段 P3：render_service

| 项 | 值 |
|---|---|
| cfg | `/system/etc/init/graphic.cfg`（start-mode=normal，由 TriggerServices 启动） |
| path/argv | `/system/bin/render_service` |
| uid:gid | `graphics: system,tp_host,data_reserve,dev_dma_heap,composer_host`（1003） |
| caps | `SYS_NICE` |
| writepid | `/dev/memcg/perf_critical/cgroup.procs`（跳过） |
| bootevent | `bootevent.renderservice.ready` |
| 启动前准备 | cfg 的 `init` job：`chmod 666 /dev/mali0`（DBY 无此节点→命令失败可忽略）、`/data/service/el0/render_service 0711 graphics:graphics`、`/data/system/RTShaderCache`、`/data/local/shader_cache/...`（runner 命令表准备）；`/dev/dma_heap`、composer HDI 客户端（`libdisplay_composer_proxy_1.5.z.so`）→ 依赖 3.3 |
| 就绪判据 | 进程存活 ≥3s；param `bootevent.renderservice.ready=true`；hilog 有 RenderService 初始化日志 |
| 失败分类 | B：composer connect 失败（→ 图形栈工作流）；B：`/dev/mali0` 缺失导致 GPU 初始化失败（→ 需 Adreno 后端，图形栈）；A：runner 下崩在 libc/权限（排查环境） |

---

## 5. 阶段 P4：foundation（BMS/AMS/WMS 宿主进程）

| 项 | 值 |
|---|---|
| cfg | `/system/etc/init/foundation.cfg`（start-mode=normal） |
| path/argv | `/system/bin/sa_main /system/profile/foundation.json` |
| uid:gid | `foundation: system,appspawn,update,data_reserve,app_install,gameservice_server`（5523） |
| caps | `SYS_PTRACE, KILL` |
| writepid | `/dev/memcg/perf_sensitive/cgroup.procs`（跳过） |
| bootevents | `bootevent.bms.main.bundles.ready`、`bootevent.appfwk.ready`、`bootevent.lockscreen.ready`、`bootevent.launcher.ready`、`bootevent.wms.ready`（由 foundation 内部各 SA 写入） |
| on-start job | `services:foundation`：一堆 `/data/service/el1/public/...` 目录与 `/data/storage/el1|el2/...`（runner 命令表准备；漏目录可能导致 BMS/AMS 初始化慢或失败） |
| 启动前准备 | samgr 就绪；`/data` 可写（f2fs img）；`/system/profile/foundation.json` 可读；`/system/app` 191 个 bundle 可读；access token 相关 `/dev/access_token_id`（preinit 已建 fake 节点；BMS 可能部分功能失败但可继续） |
| 就绪判据 | 进程存活 ≥5s；**`bootevent.bms.main.bundles.ready=true` 是核心指标**（BMS 扫描 bundle 完成，10–60s）；`bootevent.appfwk.ready=true`；`bootevent.wms.ready=true` |
| 观测 | `ps -A | grep sa_main`；`/proc/<pid>/maps` 里 libbms/libwms/libabilityms 等已加载；`hidumper -s 401 -a '-b'`（可选）；hilog 中 BMS/WMS 初始化日志 |
| 失败分类 | A：sa_main 起不来（环境）；B：BMS 卡在 bundle 扫描（/data 权限、bundle 签名、SELinux stub 的 security label 缺失）；C：WMS 卡在显示 HDI（依赖 3.3/图形栈） |
| 备注 | 若 `bootevent.bms.main.bundles.ready` 长时间不出现，先看 `/data/app/el1/bundle/public` 是否已建、`/system/app` 是否可遍历、`/data/service/el1/public/*` 目录是否齐 |

---

## 6. 阶段 P5：appspawn（应用孵化器）

| 项 | 值 |
|---|---|
| cfg | `/system/etc/init/appspawn.cfg`（start-mode=boot） |
| path/argv | `/system/bin/appspawn -mode appspawn --process-name com.ohos.appspawn.startup --start-flags daemon --type standard  --sandbox-switch on --bundle-name com.ohos.appspawn.startup --app-operate-type operate  --render-command command --app-launch-type singleton --app-visible true` |
| 注意 | cfg 的 `path` 数组每个元素是一个 argv（含内部空格的整段作为一个参数），**不要按空格拆分** |
| uid:gid | `root:root`（setuid=true 由 appspawn 自己处理 app 侧 uid） |
| caps | 无 |
| socket | `AppSpawn`：`AF_LOCAL/SOCK_STREAM, perms 0660, uid root, gid appspawn(6005)` → `/dev/unix/socket/AppSpawn` |
| 其它字段 | `sandbox:0`、`cgroup:true`、`importance:-20`、`critical:[1,4,240]`、`writepid:/dev/memcg/perf_sensitive/cgroup.procs` |
| bootevent | `bootevent.appspawn.started` |
| 启动前准备 | cfg 的 boot/init jobs：`mkdir /mnt/sandbox`、`/data/service/el1/startup/appspawn 0700 root:root` 等；`/dev/pids` pids cgroup（cfg init job：`mount cgroup none /dev/pids pids`，DBY 4.19 cgroup v1 可用；失败时 appspawn 可能仍能工作但无法精确回收应用进程）；`/dev/unix/socket` 目录 |
| 就绪判据 | `/dev/unix/socket/AppSpawn` 可 connect（可用 `nc -U` 或自写 connect 探针）；param `bootevent.appspawn.started=true` |
| 后续（M5 的最终观测） | foundation 通过 AppSpawn socket 拉起 SceneBoard：`ps` 出现 `com.ohos.sceneboard` 进程；param `bootevent.launcher.ready=true`（由 launcher/SceneBoard 写入）；再往后 `bootevent.boot.completed=true` |
| 失败分类 | A：socket 未创建/env 未传 → runner 实现 bug；B：appspawn 在 sandbox/namespace 初始化失败（--sandbox-switch on，需要 `/mnt/sandbox`、sandbox manager 配置）；B：拉起 HAP 失败（bundle 签名/权限/沙箱） |

---

## 7. 阶段 P6/P7：输入与支撑（可选，不阻塞 M5）

| 服务 | cfg / path | uid | 用途 | 就绪判据 |
|---|---|---|---|---|
| multimodalinput | `/system/etc/init/multimodalinput.cfg`；`/system/bin/sa_main /system/profile/multimodalinput.json` | input | 触摸/按键输入 | 进程存活；日志无 HDI input 缺失崩溃 |
| param_watcher | `param_watcher.cfg`；`sa_main param_watcher.json` | paramwatcher(1101) | 参数监听（WMS/AMS 可能用） | 进程存活；`bootevent.param_watcher.started=true` |
| storage_manager | `storage_manager.cfg`；`sa_main storage_manager.json` | storage_manager | 存储管理 | 进程存活 |
| hiview | `hiview.cfg`；`/system/bin/hiview` | hiview | DFX/事件 | 进程存活；`/dev/unix/socket/hisysevent` 可 connect |
| accesstoken_service | `access_token.cfg`；`sa_main accesstoken_service.json` | access_token(3020) | 权限令牌（BMS 拉起应用时会用） | 进程存活；`hidumper -s 3020`（若有） |

**建议**：M5 达成（SceneBoard 进程出现、bootevent.launcher.ready=true）后，
再按"哪个服务报错就补哪个"的原则逐个加，不要一次全上（省测试次数、便于定位）。

---

## 8. Runner / mini-init 伪代码（B0 与 B1 共用）

```c
int main_runner(void) {
    chroot("/usr"); chdir("/");
    wait_path("/dev/unix/socket/paramservice", 30000);  // B0: H7 init 提供; B1a: ns init 提供
    ensure_dir("/dev/unix/socket", 0777);
    start_hilog_catcher();                              // 复用 preinit 的 hilog_catcher
    /* P0 */ start_service("ueventd");
    wait_or_timeout(1000);                              // 不阻塞，节点已由 preinit 兜底
    /* P1 */ start_service("samgr");
    wait_param_true("bootevent.samgr.ready", 15000);
    /* P2 */ start_service("hdf_devmgr");
    start_optional("hdf_ext_devmgr");
    start_optional("composer_host"); start_optional("allocator_host"); // DBY 预期失败，不阻塞
    wait_param_true("bootevent.hdf_devmgr.ready", 30000);
    /* P3 */ start_service("render_service");
    wait_param_true("bootevent.renderservice.ready", 60000);          // 超时不阻塞
    /* P4 */ start_service("foundation");
    wait_param_true("bootevent.bms.main.bundles.ready", 120000);      // 关键长等待
    /* P5 */ start_service("appspawn");
    wait_socket_connectable("/dev/unix/socket/AppSpawn", 15000);
    /* P7 兜底 */ set_missing_bootevents_true();  // 补 19 事件里未参与的服务
    loop { reap_children(); restart_crashed(); handle_ohos_ctl_params(); }
}
```

关键点：
- `wait_param_true` 用最小 param client（`/dev/unix/socket/paramservice`，MSG_SET_PARAM/
  GET 或直接读 workspace；B0 起步阶段可先 `fork+exec /system/bin/param get` 轮询，
  简单但每次 ~50ms；M1 之后换原生 client）。
- 每个 wait 都有超时；超时**不退出**，记录日志继续下一阶段（一次实机拿到最多信息）。
- 所有服务 fork 成功即写 `startup.service.ctl.<name>=2`，避免依赖该 param 的组件等待超时。

---

## 9. 每阶段"离线可预检"清单（不需要实机）

| 检查 | 方法 | 通过标准 |
|---|---|---|
| 服务表字段完整 | `python3 scripts/gen_service_table.py` | 最小链 15 项均非 missing；19 bootevent 齐全 |
| ELF 依赖闭合 | `readelf -d <svc>` + 在 `/usr/{system,vendor,chip_prod}/lib64`、`ld-musl-namespace-aarch64.ini` 搜索路径 | 所有 NEEDED 可定位 |
| uid/gid 可解析 | 供体 `/system/etc/passwd|group` + `data/h7-service-tables.json` | 最小链 uid/gid 全部存在 |
| socket 权限 | 供体 cfg socket 定义 | 名字/类型/权限与 `/dev/unix/socket` 使用方（libbegetutil `GetControlSocket`）匹配 |
| 设备节点预置 | preinit 硬编码节点清单 vs `scripts/donor-survey4.txt` 的 `/dev` 需求 | 必需节点不缺（mali0/dma_heap 记作图形栈风险） |
| 目录预置 | 从供体 job 抽取的 mkdir/chown/chmod 清单 vs 服务清单 | 最小链涉及的 /data 目录全部覆盖 |
| 启动顺序无环 | 手动核对 `service-start-list.md` + bootevent 依赖 | samgr→hdf→render→foundation→appspawn 无反向依赖 |

---

## 10. 实机每阶段证据包（一次启动拿全）

```
/cache/h7-bringup/
├── runner.log            # runner 自己的阶段日志 [MINIRUN]
├── h7-kmsg-ds.txt        # 内核日志（preinit logger_child 已有）
├── h7-snap-ds.txt        # 进程/fd/param 快照（preinit 已有，扩展为每 10s dump）
├── hilog.bin / hilog.txt # 服务 HiLog（假 hilog catcher 已有）
├── params.txt            # 批量 `param get` 结果（19 bootevent + startup.service.ctl.*）
├── procs.txt             # ps -A / 关键服务 pid / fd 列表
└── sockets.txt           # ls -l /dev/unix/socket + connect 探针结果
```

判定：**M1 要求 runner.log 出现 `start samgr ret=0` + bootevent.samgr.ready=true**；
**M4 要求 bms.main.bundles.ready=true**；**M5 要求 AppSpawn 可连接 + SceneBoard 进程出现**。
