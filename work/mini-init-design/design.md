# 自研最小 init（备用路线）可行性设计

- 任务：shared task-12（P2 备用路线）。作者：mini-init-architect。日期：2026-11-08。
- 状态：**纯离线设计与分析**。未修改 `work/boot-image/` 任何源码，未碰实机，未刷写任何分区。
- 目标读者：Lead / 主线 init 修复者 / 后续实现者。
- 配套交付：
  - `service-start-list.md`：最小服务启动清单 + 每步验证方法（可执行 checklist）
  - `switch-criteria.md`：与主线对比、切换判据、人天/测试次数估算
  - `data/h7-service-tables.json`：从供体 cfg 离线生成的 343 个服务全量表（含最小链）
  - `scripts/gen_service_table.py`：服务表生成器（B0/B1 都靠它把 cfg 变成编译期常量表）
  - `scripts/donor-survey.txt`…`donor-survey5.txt`、`param-ipc-survey.txt`：本设计的供体证据
    （全部为只读扫描 `/var/tmp/w10sys`、`/var/tmp/w10mnt-*` 的结果）

---

## 0. 结论摘要（先看这一段）

1. **备用路线成立，但要拆成两级，不能一步跳到"全自研 PID1"：**
   - **B0（推荐首先落地，1–2 人天即可出第一个里程碑）**：H7 init 继续当 PID1，
     只保留它不可替代的内部功能（param 服务 + bootevent + ueventd 触发 + 基础 job）；
     **屏蔽全部服务 cfg**，由 preinit 预先拉起的"伴跑 runner"（静态 aarch64、
     无 libc 依赖，风格与现有 `h7_preinit` 相同）按依赖顺序 fork/exec 服务。
     一条 1–2 人天的路径就能验证"samgr 能不能被我们亲手拉起并稳定存活"，
     彻底绕开 `SERVICE_ATTR_INVALID`/ServiceStart 这条主线阻塞点。
   - **B1（任务书要求的"全自研 PID1"）**：真正替换 H7 init 当 PID1。设计见 §4。
     其成本瓶颈不是挂载/目录/fork（这些已有 preinit 代码可复用），而是
     **param 服务的跨进程共享内存工作区 ABI**：H7 客户端（libbegetutil/libsystemparam）
     直接 mmap `/dev/__parameters__/<workspace>` 并解析 param trie，
     init 侧 `/dev/__parameters__` 其实是 init 在 /dev tmpfs 上自建的目录+普通文件
     （已由 task-7 核查确认，见 `outputs/kernel-h7-port/kernel-patch-report.md` §8），
     不是内核设备。自实现 param 服务必须精确复刻 OH param 工作区结构与 socket 协议，
     与 H7 库版本不匹配就会全线读 param 失败。**这是 B1 最大风险，不是挂载。**
2. **B1 有两个子方案**：
   - **B1a（强烈建议若必须做 B1 时采用）**：自研程序当 PID1，把 H7 init 放进
     `unshare(CLONE_NEWPID|CLONE_NEWNS)+fork` 出来的 PID namespace 里当"参数/设备守护"
     （namespace 内 getpid()==1，绕开 OH init 的 `getpid()!=1` 自杀检查），
     由它提供 param/bootevent/fd_holder/ueventd；服务仍由我们在真实 PID1 侧 fork。
     省掉 param 服务复刻（约 6–10 人天），代价是 namespace/挂载隔离调试。
   - **B1b（任务书字面意义的全自研）**：自己实现 param 服务 + 工作区 + 触发/bootevent。
     18–28 人天、15–25 次实机测试，且 ABI 匹配风险高。**仅当 B0/B1a 都被证伪时才做。**
3. **切换判据（建议值，详见 switch-criteria.md）**：
   - 主线在"ServiceStart 被标 invalid"这一个门槛上，再投入 **N = 8 次实机测试（约 2 个工作日）**
     仍不能 fork 出 `samgr` 常驻 → 立即切 **B0**（不是直接切 B1）。
   - 若根因被确认为"只有打补丁改 H7 init 二进制（预链接/属性位/沙箱校验）才能修，
     且 2 天内无法离线落地"→ 不等满 8 次，直接切 B0。
   - B0 中若出现"服务必须依赖 init 服务管理器/api（fd_holder 鉴权、
     startup.service.ctl 状态、sandbox 命名空间）且 3 类以上无法用 runner 补齐" →
     升级到 **B1a**；B1a 也失败才考虑 B1b。
4. **必须校正的期望**：B0/B1 解决的是"**服务能不能起来**"，
   **不解决"桌面能不能上屏"**。H7 的 `render_service` 通过 HDI 找
   `composer_host`（`/vendor/bin/hdf_devhost -i 12 -n composer_host`，
   实现在供体 vendor 的 `libdisplay_composer_vdi_impl.z.so`，是 Kirin 显示引擎的 VDI），
   H7 的 `render_service` 还直接 `chmod 666 /dev/mali0`（Mali GPU）。
   DBY-W09 是 Adreno 650 + msm_drm，没有 mali0，也没有 Kirin composer VDI。
   因此"HMOS7 桌面"在两条 init 路线之外还依赖一条**图形栈移植工作流**
   （DBY DRM/KGSL ↔ H7 composer HDI/render_service，15–40 人天、风险独立）。
   init 路线的正确验收点是 **M5：samgr+hdf_devmgr+render_service+foundation+appspawn 常驻、
   bootevent 链闭合、sa_main 能拉起 SceneBoard 的 appspawn 请求**，
   而不是"看到桌面"。

---

## 1. 任务、约束与既有事实

### 1.1 任务

主线：修好 H7 自带 init，让它在 DBY-W09（骁龙 865/kona，内核 4.19.157）上启动全部服务。
当前卡点：用 param 触发器驱动 init 执行 `start samgr` 时，init 输出
`ServiceStart starting:samgr` 后立即 `ServiceStart invalid:samgr`（SERVICE_ATTR_INVALID）。

备用路线：自研 PID1，绕过 H7 init，自己按依赖顺序 fork H7 服务，目标进 HMOS7 桌面（launcher）。

### 1.2 硬约束（本任务）

- 只做离线设计与分析；只写 `work/mini-init-design/`；不修改 `work/boot-image/` 源码；不碰实机。
- 不刷任何分区（包括 recovery_ramdisk / boot / super），不重启设备。
- 供体（H7，HarmonyOS 7 / WKI-W10）只读：`/var/tmp/w10sys`（system）、
  `/var/tmp/w10mnt-vendor`、`/var/tmp/w10mnt-sys_prod`、`/var/tmp/w10mnt-chip_prod`。
- OH 参考源码（只读）：`work/openharmony-init-reference`（commit 970d25f5）。

### 1.3 已确证的事实（设计依据）

| # | 事实 | 证据 |
|---|---|---|
| F1 | 现有 preinit 已能把 H7 root 完整搭好：`/usr` = overlayfs(H7 system EROFS + tmpfs upper)，`/usr/{vendor,chip_prod,sys_prod,cust}` 为供体 EROFS，`/usr/{proc,sys,dev,tmp,data,metadata,log}` 挂好；binderfs 以 fstype `binder` 挂到 `/usr/dev/binderfs` 并以 `/dev/{binder,hwbinder,vndbinder}` 符号链接暴露；`/dev/unix/socket` 已建；假 hilog `hilogInput` dgram server 已能抓到 H7 init 的 HiLog；DRM/面板文字日志页已从 preinit 侧输出 | `work/boot-image/h7/h7_preinit_v62.c`（§1183-1443）及 ROUND23–29 报告 |
| F2 | H7 init 以 PID1 运行 322s 稳定；内部 param 服务 socket `/dev/unix/socket/paramservice` 已监听；H7 `/system/bin/param set` 可用；param 触发器能驱动 init 执行自定义 job 的 `start samgr` | ROUND28 §2.2、ROUND29 §1 |
| F3 | init 还在 `PostInitTriggers` 前（或服务启动调度链的某处）停住；任何 `start <service>` 都因服务在 **parse 阶段**已被置 `SERVICE_ATTR_INVALID` 而拒绝。`IsServiceInvalid()` 先看 attribute 位，再 stat(argv[0])；ds69 的 `starting:samgr → invalid:samgr` 属"进入 stat 前已 invalid"分支 | ROUND29 §2；`work/userspace-audit/evidence/init-re/init-servicestart.ann.txt`；并行 task-8 正在定位 parse 阶段写 INVALID 的代码点 |
| F4 | H7 init 必须 PID1：`main()` 里 `getpid() != 1` 直接 return（OH 标准实现如此，H7 fork 同源） | `work/openharmony-init-reference/services/init/main.c:45` |
| F5 | init 的 param 存储：`/dev/__parameters__` 是 init **自建目录 + 普通文件 mmap**（不是内核设备）；客户端 libbegetutil/libsystemparam 走 `/dev/unix/socket/paramservice`，且共享工作区经 mmap 直读 | `outputs/kernel-h7-port/kernel-patch-report.md` §8（task-7 核查）；`scripts/param-ipc-survey.txt` |
| F6 | 33 个关键 init 相关符号（`SystemWriteParam/StartParamService/GetParameter/...`）由 `libbegetutil.z.so`、`libsystemparam.z.so` 提供；`ueventd`、`appspawn` 等核心二进制 import `SystemReadParam/InitParamWorkSpace/GetControlSocket/SetParameter` | `scripts/donor-survey5.txt` §A |
| F7 | 服务间"启动/停止"控制实际上走 param：`ServiceControl()` 写 `ohos.ctl.start/stop/term`，状态回写 `startup.service.ctl.<name>`；`ServiceControl` 只被 `samgr`、`hdf_devmgr` 等 import | `interfaces/innerkits/service_control/service_control.c`；survey5 §A |
| F8 | 服务 cfg 规模：283 个 cfg、343 个服务名/350 个定义；start-mode：boot 11、normal 270、condition 62。全部 job 命令统计：chown 1787、chmod 1750、mkdir 1011、write 218、start 99、setparam 78、exec 17…… | `data/h7-service-tables.json`；`scripts/gen_service_table.py` 输出 |
| F9 | H7 的 service 声明了 19 个 bootevent；全部 fire 后 init 才写 `bootevent.boot.completed=true`（bootevent 插件按声明清单计数） | `services/modules/bootevent/bootevent.c`；`scripts/dump_bootevents.py` 输出 |
| F10 | 核心服务的真实依赖：`render_service` → `composer_host` HDI（chip_prod 的 `/vendor/bin/hdf_devhost`）+ `/dev/mali0`；`foundation` 是 `sa_main + /system/profile/foundation.json`（内含 SA 401 BMS / 4606 WMS / 4607 screen_session_manager / 180 AMS / 501 appms 等）；launcher 是 `/system/app/SceneBoard/*.hap`（com.ohos.sceneboard），由 foundation(BMS/AMS) 经 appspawn 拉起 | `scripts/survey_donor2.sh` C/D、`scripts/donor-survey3.txt` |
| F11 | 交叉编译现状：WSL 有 clang 21 + lld（可产 aarch64 静态 freestanding 二进制，现有 preinit 即此方式）；**没有** aarch64 glibc/musl 交叉 sysroot、没有 qemu-user | `scripts/toolchain-check.txt` |

### 1.4 供体服务可"绕过 init 的服务管理器"被直接 fork 的前提

- 服务 binary 全部是 H7 root 内的动态 musl PIE，`PT_INTERP=/lib/ld-musl-aarch64.so.1`，
  namespace 配置在 `/system/etc/ld-musl-namespace-aarch64.ini`（chroot 到 `/usr` 后路径全部成立）。
  preinit 已验证 H7 ELF 可在 DBY 上运行（loader/init/param/gpu probe 等历史证据）。
- 服务需要的环境：`PATH/HOME` 之外，**每个 cfg socket 由 init 预先创建并 bind，
  fork 前 `setenv("OHOS_SOCKET_<SocketName>", "<fd>")` 且清 CLOEXEC**，子进程靠
  `GetControlSocket("AppSpawn")` 之类的环境变量拿 fd（`init_service_socket.c:SetSocketEnvForService`）。
  这条机制我们完全可以照抄。
- 服务被 fork 时的 uid/gid/caps/secon 由 init 设置；**我们只需复刻 uid/gid/caps 与工作目录**，
  secon（SELinux）已被现有 stub 绕过（`libload_policy.z.so` → 空实现，见
  `work/boot-image/h7/libload_policy_stub.c`），不需要 setcon。
- 服务对 init 的"隐藏依赖"只有三类（survey5/OH 源码核实）：
  1. param 服务（几乎每个服务都通过 libbegetutil 读写 param）——B0 由 H7 init 提供；
  2. `fd_holder`（`/dev/unix/socket/fd_holder`，只有 libbegetutil 内部引用，
     核心 5 个服务二进制**没有** import `ServiceSaveFd/ServiceGetFd`）→ 最小链可不复刻；
  3. `ServiceControl`（param 写 `ohos.ctl.*`）→ B0 中即使没有 init 服务管理器，
     也不会让 samgr/foundation/appspawn 启动失败（它们只在按需拉起别的 SA 时用；
     核心链的 condition 服务可由 runner 主动启动兜底）。

---

## 2. 路线分解

```
                      ┌──────────────────────────────────────────────┐
  现有能力：preinit  │ 挂 /usr overlay、vendor/chip_prod/sys_prod、   │
  (已实测, 322s 稳定) │ proc/sys/dev(tmpfs)+binderfs、data/meta/log、  │
                      │ /dev/unix/socket、假 hilog、SELinux stub、   │
                      │ reboot_trap/kick_pid1 LD_PRELOAD、DRM 日志页 │
                      └──────────────────┬───────────────────────────┘
                                         │
        ┌────────────────────────────────┼────────────────────────────────┐
        │ M 主线                          │ B0 伴跑 runner（推荐先做）        │
        │ 修 H7 init 的 ServiceStart      │ H7 init 当 PID1（只留 param/     │
        │ （SERVICE_ATTR_INVALID 根因）   │ bootevent/ueventd 触发），屏蔽    │
        │                                 │ 服务 cfg；preinit 另起 runner    │
        │                                 │ 按表 fork 服务                    │
        └────────────────────────────────┴──────────────┬─────────────────┘
                                                        │
                            ┌───────────────────────────┴────────────────────┐
                            │ B1a 自研 PID1 + H7 init 放进 PID/mount namespace │
                            │ 当 param/设备守护（省 param 复刻）                │
                            └───────────────────────────┬────────────────────┘
                                                        │
                            ┌───────────────────────────┴────────────────────┐
                            │ B1b 全自研 PID1 + 自实现 param 服务/工作区        │
                            │ （任务书字面路线，成本/风险最高）                 │
                            └────────────────────────────────────────────────┘
```

三条备用子路线的取舍建议：

| 维度 | B0 伴跑 runner | B1a 自研 PID1 + 命名空间 init | B1b 全自研 PID1 |
|---|---|---|---|
| 是否绕过 ServiceStart invalid | **是**（完全不经过 init 服务管理器） | 是 | 是 |
| param 服务 | 复用 H7 init（零成本、ABI 原生） | 复用 H7 init（namespace 内） | 自实现（最高风险） |
| bootevent/boot.completed | 复用 H7 插件；缺事件由 runner 补写 param | 复用 | 自实现计数逻辑 |
| ueventd | runner 起 H7 ueventd（或让 init cfg 起） | 同上 | 自实现 spawn + 按 ueventd.config 建节点 |
| fd_holder / control_fd | 可不用（核心链不依赖） | 可不用 | 需要最小实现（samgr 的 ServiceControl 走 param，不必须 fd_holder） |
| PID1 控制权（reboot/console/panic） | 仍在 H7 init（需 CAP_SYS_BOOT 已 drop + LD_PRELOAD 兜底） | 我们掌控 | 我们掌控 |
| 预计到 M5（核心服务常驻） | **4–7 人天 / 6–10 次测试** | 10–15 人天 / 10–15 次测试 | 18–28 人天 / 15–25 次测试 |
| 主要风险 | init 的 job/插件副作用（已有 322s 稳定基线，风险低） | pidns/mountns 下的 /proc、/dev 共享、init 自检 | param 工作区 ABI 与 H7 库不匹配（可能直接推翻） |
| 建议 | **先做** | B0 被 init 副作用卡死时 | 最后手段 |

---

## 3. B0：伴跑式最小 runner（推荐的第一步）

> 本任务书要求"最小自研 PID1 方案"，B0 不是完整 PID1，但它是**把 B1 的服务启动内核
> 先做出来并立刻可用**的最小切片；B1 的 90% 代码（服务表、fork/exec、socket 准备、
> 顺序控制、日志）在 B0 里就已经写好并验证。因此先写 B0。

### 3.1 形态

- 新二进制 `h7_mini_service_runner`（aarch64 静态、无 libc，与 preinit 同构建方式；
  或后续引入 musl 后改静态 musl，见 §4.4）。
- 由 preinit 在 chroot 前 `clone()` 出一个子进程；子进程：
  1. `chroot("/usr")` + `chdir("/")`；
  2. 等 `/dev/unix/socket/paramservice` 出现（poll open，≤30s）；
  3. 加载编译期烘焙的服务表（`data/h7-service-tables.json` → `services_min.h`）；
  4. 按 §5 的顺序 fork/exec 服务；写自己的日志到 `/cache/h7-bringup/runner.log`
     + `/dev/kmsg`（`[MINIRUN]` 前缀）。
- 真实 PID1 仍是 H7 init。**init 侧把全部服务 cfg 屏蔽**（preinit 已有 `mask_cfg_dirs()`，
  扩展为把 `/usr/system/etc/init` 也 tmpfs 覆盖；`init.cfg` 保留但删掉
  `mksandbox`/`start watchdog_service` 等已验证会带来副作用的行——现 v56+ 已这么做）。
  这样 init 只做：基础挂载、param 服务、参数加载、pre-init/init 基础 job（mkdir/chown/
  chmod/write 等，正是我们需要的目录准备），然后进事件循环；不会再碰服务管理器。
- 服务启动、重启、日志由 runner 负责，init 不会干预（它不认识这些 pid）。

### 3.2 为什么 B0 能立刻验证核心问题

- `SERVICE_ATTR_INVALID` 只存在于 H7 init 的服务管理器路径；runner 直接 `fork+exec`
  `/system/bin/samgr`，不经过任何 cfg/属性检查。samgr 是否起得来只取决于：
  binderfs/`/dev/binder`、uid/gid/caps、param 服务、musl 运行环境——全部在现有
  preinit 环境里已具备或可立即验证。
- 一旦 samgr 常驻并能被 binder 客户端连接，就等于证明"绕过 H7 init 服务管理器"这条路
  可行，主线可以安心继续修 init（两条路线并行），或者直接转 B1a 深化。

### 3.3 B0 需要的最小服务表与顺序

见 `service-start-list.md`。B0 阶段只做 M0–M5（ueventd → samgr → hdf_devmgr →
render_service/composer_host → foundation → appspawn），M6/M7（input/launcher）留给
图形栈工作流就绪后。

### 3.4 B0 的已知缺口与补偿

| 缺口 | 影响 | 补偿 |
|---|---|---|
| init 不再写 `startup.service.ctl.<name>` | 依赖该 param 的 init job（如 audio_server 条件启动）不会触发 | runner 在服务 fork 成功后自己 `param set startup.service.ctl.<name> 2`（H7 `/system/bin/param` CLI 可用，或 runner 内最小 param client） |
| fd_holder 不认识 runner 的服务 | 若服务申请代持 fd 会被拒（核心 5 服务不申请，见 F6/§1.4） | M0–M5 不处理；M6 若需要，runner 自己在 `/dev/unix/socket/fd_holder` 起同协议最小服务（~150 行） |
| critical 服务崩溃不再触发 reboot | 崩溃更"安全"，但少了自恢复 | runner 实现 restart（非 critical 退避重拉），不实现 reboot |
| `writepid` 目标 cgroup 不存在 | 仅日志告警 | runner 只写已存在的 pid 文件，不存在则跳过 |
| init 的 job 副作用被屏蔽后部分目录缺失 | 服务启动时 ENOENT | runner 内置 §5.2 的目录准备命令表（从供体 job 抽取的 mkdir/chown/chmod 子集） |

---

## 4. B1：自研最小 PID1 详细设计（任务书主体）

### 4.1 目标与非目标

**目标**：一个静态 aarch64 无 libc 依赖（或静态 musl）的 PID1，替换 `/system/bin/init`：
完成挂载/设备/目录准备，提供/复用参数与事件服务，按依赖顺序 fork H7 服务，
达到 M5（核心服务常驻 + bootevent 闭合），并为 M6/M7 留出扩展位。

**非目标**（不属于 B1，属于图形栈工作流）：H7 composer HDI 在 DBY msm_drm 上的实现、
render_service 的 Adreno/KGSL 后端、输入 HDI、launcher 上屏。

### 4.2 阶段骨架（S0–S8）

```
S0 内核 → preinit（现有）：搭 /usr overlay、供体 EROFS、proc/sys/dev tmpfs、
    binderfs、data/metadata/log、/dev/unix/socket、假 hilog、SELinux stub、
    LD_PRELOAD 兜底、DRM 日志页。（不改）
S1 选择模式：preinit 读 /cache/h7-bringup/mini-init.mode
    （或 boot cmdline / 文件存在性）→ 决定 exec H7 init（现状）还是 exec mini-init。
S2 mini-init 接管：chroot("/usr") 已完成；mkdir /dev/unix/socket；起假 hilog
    （复用 preinit 的 hilog_catcher 代码，搬进 mini-init 或保留独立子进程）。
S3 文件系统与设备：校验 preinit 已挂载的挂载点（表见 §4.3），补齐 /dev/pts、
    /dev/shm、/dev/mqueue、/dev/socket 等只在 B1 需要的点；起 ueventd（§4.5）。
S4 参数守护（二选一：B1a 命名空间 H7 init / B1b 自实现 param 服务，见 §4.6）。
S5 基础 job 子集：执行从供体 job 抽取的 mkdir/chown/chmod/write/symlink/mount 命令表
    （编译期烘焙，见 §4.7）。
S6 服务启动：按 §5/§service-start-list 的顺序 fork/exec；每步用 param/进程/socket
    就绪判据推进（见 §4.8）。
S7 bootevent 闭合：补写未实现的 bootevent 为 true；等待/主动写
    bootevent.boot.completed=true（§4.9）。
S8 主循环：SIGCHLD 收尸 + 简单 restart + 接受 `ohos.ctl.start/stop` param 请求
    （B0 不需要，B1 需要，见 §4.10）；不实现 critical reboot
    （保持 CAP_SYS_BOOT 从 bounding set 中 drop，沿用 preinit 现状）。
```

### 4.3 挂载与文件系统清单（B1 版）

preinit 已经完成绝大部分（F1）；B1 只需**校验并补**以下内容。所有路径都是 `/usr` 为新根。

| 挂载点/路径 | 类型 | 参数/说明 | 现状 |
|---|---|---|---|
| `/proc` | proc | 默认 | preinit ✓ |
| `/sys` | sysfs | 默认 | preinit ✓ |
| `/sys/fs/pstore` | pstore | nodev,noexec,nosuid（init.cfg 里有；B1 补挂即无则跳过） | B1 补 |
| `/dev` | tmpfs | size=64m,mode=0755 | preinit ✓ |
| `/dev/binderfs` | binderfs | fstype **`binder`**（不是 `binderfs`），建后 symlink /dev/{binder,hwbinder,vndbinder} | preinit ✓（已实测 binderfs_mount=0、binder open fd=3） |
| `/dev/pts` | devpts | gid=5,mode=0620 | **B1 补**（H7 init 自己会挂；B1 需自己挂） |
| `/dev/shm` | tmpfs | mode=0777 | **B1 补** |
| `/dev/unix/socket` | 目录 | 0771 root:system 级别；paramservice/fd_holder/init_control_fd/hilogInput 等都在此 | preinit 建目录 ✓，socket 由 param 守护/runner 建 |
| `/dev/__parameters__` | 目录+普通文件 | **不是设备**：param 守护创建目录，按 workspace 名创建文件并 mmap | 由 param 守护建（B1a 是 H7 init，B1b 需自建） |
| `/data` | f2fs loop | 供体 data.img | preinit ✓ |
| `/metadata` | ext4 loop | 供体 metadata.img | preinit ✓ |
| `/log` | ext4 物理 cache | 复用 sda10 | preinit ✓ |
| `/tmp` | tmpfs | 0777 | preinit ✓ |
| `/vendor,/chip_prod,/sys_prod,/cust` | erofs | 供体镜像 | preinit ✓ |
| `/mnt/sandbox` | 目录 | appspawn 用；`mkdir /mnt/sandbox` | B1/B0 补（命令表） |
| `/mnt/data`/`/mnt/cache` | — | 现有 preinit 自用（新根外），B1 不需要动 | — |

### 4.4 服务启动原语（B1/B0 共用，最核心的代码）

`fork_exec_service(svc)` 的精确步骤（顺序不可乱，参考 OH
`init_common_service.c:SetPerms/SetUidGid` 与 `init_service_socket.c`）：

1. **准备 socket（fork 前，父进程）**：
   - 对 cfg 的每个 socket：`AF_UNIX`→`socket(AF_UNIX, type, 0)`；
     `bind("/dev/unix/socket/<name>")`；stream 加 `listen(128)`；
     `chmod`/`chown` 按 `permissions/uid/gid`；dgram 用 0222/0660 等。
   - `family=AF_NETLINK`（ueventd）：`socket(AF_NETLINK, SOCK_DGRAM, NETLINK_KOBJECT_UEVENT)`，
     `SO_PASSCRED`、`SO_RCVBUFFORCE`、`SOCK_CLOEXEC|SOCK_NONBLOCK`。
   - 记录 fd，fork 子进程后：`fcntl(fd, F_SETFD, 0)`（清 CLOEXEC）+
     `setenv("OHOS_SOCKET_<name>", "<fd>")`。
2. **fork()**。
3. **子进程**：
   a. `setsid()`（appspawn/foundation 等需要脱离控制终端；OH 在 RunChildProcess 里对
      daemon 服务做 `setsid()`，B0/B1 统一做，风险低）；
   b. 重定向：stdin/stdout/stderr → `/dev/kmsg`（写模式）或 `/dev/null`；
      `file` 字段（如 samgr 的 `/dev/kmsg rd 0660 root system`）由父进程打开后 dup 给子进程；
   c. `chdir("/")`；
   d. `setgroups(gidCnt, gidArray)` → `setgid(gid[0])` → `setuid(uid)`
      （顺序：groups→gid→uid，确保补组不丢）；
   e. caps：`prctl(PR_CAPBSET_DROP)` 清空非 cfg caps，`capset` 设置
      permitted/inheritable/effective（若目标 uid 非 0 且需要 caps，则先
      `prctl(PR_SET_KEEPCAPS,1)` 再 setuid，再 capset）；**secon 跳过**（SELinux 已 stub）。
   f. `execv(path, argv)`；失败写 kmsg 后 `_exit(127)`。
4. **父进程**：记录 pid→service 映射；写 `startup.service.ctl.<name>=2`
   （B0：用 param CLI/最小 client；B1：走自己的 param 服务）；若 cfg 有 writepid 且路径存在，
   写 pid；注册 SIGCHLD restart 状态机。
5. **就绪判据**（父进程侧）：进程存活 + 该服务的 bootevent param 变为 true /
   对应 socket 可 connect（按 §4.8 表）。

### 4.5 ueventd 的拉起（B1 必须，B0 建议）

- 在供体里 ueventd 是一个普通 cfg 服务（`ueventd.cfg`，`start-mode: condition`，
  由 `init.cfg` 的 `pre-init` job `start ueventd` 拉起），socket 是
  `AF_NETLINK/SOCK_DGRAM/NETLINK_KOBJECT_UEVENT`，fd 通过 `OHOS_SOCKET_ueventd` 传给进程。
- B1：在 S3 中按 §4.4 起 ueventd（uid ueventd，caps DAC_OVERRIDE/MKNOD/CHOWN/FOWNER/
  CAP_SETGID），读取 `/system/etc/ueventd.config` 由 ueventd 自己处理；
  B0：同样由 runner 起（尽早，在第 2 个 fork）。
- 失败兜底：现有 preinit 已硬编码 mknod 了 H7 启动必需的节点
  （`/dev/{urandom,random,null,zero,full,tty,ptmx,console,binder,hwbinder,vndbinder}`、
  `/dev/{access_token_id,dsm,dubai,hw_random,device-mapper,ashmem,ion,power_watchdog,
  hw_shutdown_watchdog}`、fake block by-name 节点）。ueventd 起不来时，核心链仍可能推进；
  后续 HDF 需要更多节点时再补。

### 4.6 参数守护：B1a（复用 H7 init）与 B1b（自实现）对比

**为什么 param 是 B1 的核心难点**（F5/F6）：

- 客户端（libbegetutil/libsystemparam）的读路径是 **mmap `/dev/__parameters__/<workspace>`
  共享文件 + param_trie 解析**，写/等待/watch 走 `/dev/unix/socket/paramservice`
  的 `ParamMessage`（MSG_SET_PARAM / MSG_WAIT_PARAM / MSG_ADD_WATCHER /
  MSG_DEL_WATCHER / MSG_NOTIFY_PARAM / MSG_SAVE_PARAM；内容为
  type+contentSize 的 TLV：PARAM_NAME/PARAM_VALUE/PARAM_LABEL/PARAM_WAIT_TIMEOUT）。
- init 侧的 param 服务还要：加载 `/system/etc/param/**`（273 个 .para + ohos_const；
  按 `/system < /chipset < /sys_prod < /chip_prod` 优先级）、persist 参数文件、
  DAC/权限（`*.para.dac`）、触发（`param:` 条件 job）、bootevent 计数、
  `ohos.ctl.start/stop/term` 特殊参数处理。
- 工作区结构必须与 H7 库的编译版本一致（`ohos.para.size` 给出各 workspace 大小，
  如 `bootevent_param=2097152`），否则客户端 mmap 后解析失败。
  **用 OH 参考源码（970d25f5）重写需要先确认它与 H7 二进制同代**；
  版本不符会导致"param get 返回空/服务随机失败"，很难定位。

**B1a 做法（推荐若必须做 B1 时采用）**：用 `unshare(CLONE_NEWPID | CLONE_NEWNS)` +
`fork()` 让 H7 init 在子 namespace 里当 pid 1（绕开 F4 的 `getpid()!=1` 退出），由它完成：
- param 服务 + `/dev/__parameters__` 工作区；
- bootevent 插件、`ohos.ctl.*` 参数处理、服务状态 param 写入；
- 可选：fd_holder/init_control_fd（socket 路径共享，客户端跨 namespace 可连）。

> **关键设计约束与解法（不做会直接失败）**：H7 init 在 `MountBasicFs()` 里会
> `if (access("dev/null",F_OK)!=0) mount("tmpfs","/dev",...)` —— 即**只有 /dev/null
> 不存在时才会新建 /dev tmpfs**（`services/init/standard/device.c:30-39`）。
> 如果让它在自己的 mount namespace 里新建 /dev，那么 `/dev/__parameters__/<workspace>`
> 只会出现在那个私有 tmpfs 里，namespace 外的服务/runner 看不到（param 客户端 mmap 失败），
> 且 mount 传播不会从子 namespace 反向传给父。**解法**：在 ns 入口子进程里先把宿主 /dev
> 以 `MS_REC|MS_BIND` 递归 bind 到 ns 的 /dev（同一 tmpfs 超级块，且 binderfs 作为子挂载
> 一并带过来，**不要重新 mount binderfs**——4.19 的 binderfs refcount 缺陷会 panic，
> 见 AGENT_HANDOFF §6），再 exec H7 init：
> - init 看到 /dev/null 已存在 → 跳过 /dev tmpfs 挂载 → 直接在共享 tmpfs 上创建
>   `/dev/__parameters__/` 与 `/dev/unix/socket/paramservice` → **namespace 内外的
>   客户端都能 mmap/connect**；
> - init 的 /proc、/sys、/mnt、/storage 挂载都发生在它私有的 mount namespace 里，
>   不会破坏宿主视图（它的 `/mnt`/`/storage` 临时挂载不会影响我们）。
> 结构：真实 PID1（mini-init）→ `unshare(CLONE_NEWPID|CLONE_NEWNS)` → fork 出 ns 内
> pid 1 子进程 → 该子进程 bind /dev、drop CAP_SYS_BOOT、exec H7 init；runner 与所有服务
> **留在宿主 namespace**（受 init 的 pid namespace 隔离保护，init 的 kill/reboot 路径
> 尽量触不到它们）。
> 残余风险：init 的 param 服务用 `SO_PEERCRED` 取客户端 pid 时，跨 pidns 的客户端
> 会看到 pid=0（uid/gid 正常）。H7 param DAC 主要按 uid/gid 判定，风险低，但需在 M1
> 前用 `/system/bin/param set` 从宿主 ns 实测一次写权限；若被拒，再退回"runner 与 init
> 同 ns"方案（见下）。另一种更简单的备选：把 init 的 getpid 检查用二进制补丁 NOP 掉、
> 不建 namespace —— 但会失去隔离且 init 的 panic 路径更危险，不推荐。
- 需要额外 patch/预置：
  - 子 namespace 内 `/proc` 要单独 mount（否则 init 看到宿主 /proc，getpid 语义会暴露）；
  - H7 init 的 `ExecReboot("panic")` 路径：fork 子进程前必须 drop `CAP_SYS_BOOT`
    （preinit 现在只对自身 drop，需要在 mini-init 里对 ns 入口子进程再做一次
    `PR_CAPBSET_DROP(22)`），否则子 init 的 panic 路径会真的重启设备；
  - 子 init 会和我们的 runner 抢 `/dev/unix/socket/*`：约定 paramservice/fd_holder/
    init_control_fd 由 H7 init 建，AppSpawn/CJAppSpawn/... 服务 socket 由 runner 建；
  - H7 init 的 `mksandbox`/`start watchdog_service` 等 job 行仍要按现有 preinit 的
    `patch_init_cfg()` 方式删掉。
- 风险：H7 init 在 namespace 内可能因 mount 失败触发 panic 路径（已有 SELinux/param
  两个 stub 先例，必要时再加 stub 插件）；`/proc/1/*` 相关代码可能假设自己是全局 1
  （影响面：fd_holder 的 SO_PEERCRED 比对——核心链不用）。
- 预计：**10–15 人天**（比 B0 多出的部分主要是 namespace 调试与 ns 内启动编排），
  **核心收益：完全不碰 param ABI**。

**B1b 做法（不推荐，仅记录）**：自实现 param 服务。分解：
- `param workspace`（mmap 文件 + trie + 读写锁）：2–3 人天，**ABI 匹配风险最高**；
- socket 服务端（6 种消息 + 响应）：1.5–2 人天；
- .para/.para.dac 加载与优先级：1–2 人天；
- 触发/job 引擎（`param:` 条件、`trigger` 命令）：1.5–2 人天；
- bootevent 计数 + `ohos.ctl.*`：1 人天；
- 合计 6–10 人天，且需要拿 H7 的 `libsystemparam` 做交叉验证（只能实机）。
若走 B1b，建议**先做 ABI 探针**：在现有环境（H7 init 当 PID1）里用 `/system/bin/param
get` 与自建 client 读写 workspace，dump 结构，确认 OH 源码版本与 H7 库一致后再投入。

### 4.7 基础 job 子集（B1/B0 命令表）

供体全部 job 共 3350+ 条命令（F8），但 B1/B0 只需要"准备服务运行环境"的一小部分。
建议实现以下命令（从供体 job 抽取并烘焙为 C 表，不解析 JSON）：

| 命令 | 用途 | 实现 |
|---|---|---|
| `mkdir <path> [mode] [uid] [gid]` | /data、/mnt/sandbox、服务数据目录 | mkdirat + chmod + chown |
| `chmod` / `chown` | 上述目录/socket | 系统调用 |
| `write <path> <value>` | /proc/sys 调优（net.unix.max_dgram_qlen=600 等） | open+write |
| `mount <src> <tgt> <fstype> [flags]` | pstore/devpts/shm/cgroup | mount |
| `symlink` / `rm` / `rmdir` | /dev 节点、清理 | 系统调用 |
| `export <K> <V>` | 服务环境变量（init.cfg 的 DOWNLOAD_CACHE/TMPDIR 等） | setenv 表 |
| `setparam <k> <v>` | 启动期 param（含 `bootevent.*` 兜底） | param client |
| `start <svc>` | 服务表内服务 | fork_exec_service |
| `exec <path> [args]` | 一次性子进程（如 access_token 初始化脚本） | fork+exec，不回填 |
| `restorecon` / `ifup` / `ohsetprop` / `syncexec` | 无 SELinux/网络/属性域时的**空实现** | no-op + 日志 |
| `wait <path> [timeout]` | init.cfg 里少数 wait 命令 | poll stat |

**不实现**：`mksandbox`、`trigger`（通用 job 调度）、`loadcfg`、`bootchart`、
`bootfail_*`、`stopAllServices`、`reset`、`unset_bootevent`（用直接写 param 代替）、
`init_quickfix_process`、`hmos_custom_init` 等厂商扩展。

### 4.8 启动顺序与就绪判据（B1 与 B0 共用）

顺序不是"fork 完再下一个"的强串行，而是"**阶段串行 + 阶段内并发 + 就绪判据推进**"。
每步的完整表（含 cfg 路径、argv、uid/gid/caps、socket、bootevent、观测点）在
`service-start-list.md`；这里只给顺序与判据：

| 阶段 | 服务 | 进入下一阶段的判据 |
|---|---|---|
| P0 | ueventd | `/dev/.ueventd_trigger_done` 出现或 `/dev/binder` 存在（preinit 已建）→ 直接继续 |
| P1 | samgr | 进程存活 ≥2s；`/proc/<pid>/fd` 含 `/dev/binder`；param `bootevent.samgr.ready=true`（samgr 自己会写） |
| P2 | hdf_devmgr、hdf_ext_devmgr、composer_host、allocator_host | `bootevent.hdf_devmgr.ready=true`；`/dev/hdf` 相关节点出现（HDF 驱动加载成功的最强信号） |
| P3 | render_service | 进程存活 ≥3s；`bootevent.renderservice.ready=true`；若失败看是否卡在 composer HDI（这是图形栈问题的第一现场） |
| P4 | foundation | 进程存活 ≥5s；param `bootevent.bms.main.bundles.ready=true`（BMS 扫完 /system/app 的 191 个 bundle，可能需要 10–60s）；`bootevent.appfwk.ready=true`、`bootevent.wms.ready=true` |
| P5 | appspawn | `/dev/unix/socket/AppSpawn` 可 connect；`bootevent.appspawn.started=true`；随后 SceneBoard 由 foundation 经 appspawn 拉起（观测 `/proc` 出现 `com.ohos.sceneboard` 进程 + param `bootevent.launcher.ready=true`） |
| P6 | multimodalinput（可选，UI 交互需要） | 进程存活；无崩溃循环 |
| P7 | 支撑服务（可选）：param_watcher/storage_manager/hiview/accesstoken_service | 按需，不阻塞 M5 |

**bootevent 闭合策略**：H7 init（B0/B1a）会按 19 个声明事件计数（F9）。
对最小链没有启动的服务（accountmgr、huks、netmanager、powermgr、avsession、
concurrent_task_service、bootanimation 等），在 M5 之后由 runner/mini-init
直接 `param set <event> true`，让计数器归零并写 `bootevent.boot.completed=true`；
B1b 则自己维护该计数。**注意**：`bootevent.param_watcher.started` 等事件也可直接置 true
（相当于"声明该组件本次不参与启动"），这是 Bring-up 阶段合法做法，后续再逐个补真实服务。

### 4.9 需要复刻的 init 功能矩阵

| init 功能 | B1 最小子集 | 是否必须（M0–M5） | 估时（人天） | 风险/说明 |
|---|---|---|---|---|
| 挂载/基础 fs | 校验 preinit 挂载 + devpts/shm/pstore（§4.3） | 必须 | 0.5 | preinit 已 90% |
| 目录/文件/权限命令 | §4.7 命令表 | 必须 | 1 | 从供体 job 抽取生成，机械工作 |
| socket 预创建 + env fd 传递 | §4.4 步骤 1 | 必须 | 0.5 | 协议简单，已核实 |
| fork/exec + uid/gid/caps/cwd | §4.4 步骤 2–3 | 必须 | 1 | caps 细节需实测 |
| ueventd | spawn H7 ueventd + netlink socket | 必须 | 0.5 | preinit 已兜底设备节点 |
| param 服务 | B1a 复用 H7 init；B1b 自实现 | 必须 | 0 / 6–10 | **B1 最大风险点** |
| bootevent/boot.completed | 直接写 param + 计数（B1b） | 必须 | 0.5–1 | B0/B1a 复用 H7 插件 |
| service 状态 param（startup.service.ctl.*） | fork 成功后写 2 | 需要 | 0.25 | 影响条件启动的 job |
| 服务重启 | 非 critical 退避重启；不实现 critical reboot | 建议 | 0.5 | 保持设备安全 |
| SIGCHLD/僵尸回收 | waitpid(-1, WNOHANG) 循环 | 必须 | 0.25 | |
| fd_holder | 不实现（核心链不依赖，F6/§1.4） | 否 | 可选 0.5 | 若 M6 需要 |
| init_control_fd / service 控制面 | 不实现（ServiceControl 走 param，B1b 需处理 `ohos.ctl.start`） | B1b 需要 | 0.5 | B1a 由 H7 init 提供 |
| SELinux 上下文/secon | 跳过（stub 保持） | 不需要 | 0 | 已有 stub；注意部分服务会打印 getenforce 失败但继续 |
| sandbox（system/chipset sandbox、sandbox 配置） | 跳过（所有服务按 sandbox=0 启动） | 不需要 | 0 | appspawn 的 `--sandbox-switch on` 是 app 侧沙箱，M5 不验证 |
| seccomp | 跳过 | 不需要 | 0 | 服务自身仍可能加载策略；失败会打日志 |
| prelink / prelink list | 跳过（`PrelinkReady`/`using prelink list` 是 H7 优化，非必需） | 不需要 | 0 | 若服务缺 prelink 映射，最多启动慢 |
| cgroup（/dev/memcg、/dev/cpuset、/dev/frz） | 可选：mkdir/mount cpuset+pids（appspawn 的 `/dev/pids` 需要） | appspawn 需要 | 0.5 | 内核 4.19 cgroup v1 可用；写失败不致命 |
| watchdog/kickdog/boot_detector | 不实现；`kick_pid1`/`reboot_trap` LD_PRELOAD 保持（静态 init 不受影响，但服务需要 kick？） | 否 | 0.5 | H7 内核有 watchdog 驱动（DBY 有 shutdown_wdt/hw_kpwd），不 kick 可能导致 300s 后重启——**M5 观测窗口内可接受，长时间验证需要补 kick 或 stub** |
| hilogd | 不启动（已有实测：hilogd 是 DBY 早期复位元凶，ROUND23）；保留假 hilog catcher | 必须 | 0 | 复用 preinit |
| 重启/关机处理 | 最小：SIGTERM→停服务；reboot 命令→ reboot(2)（CAP_SYS_BOOT 已 drop 则失败） | 建议 | 0.25 | 保持"不重启"安全策略 |
| 厂商 job 命令 | 空实现或直接跳过 | 不需要 | 0 | 见 §4.7 |

**B1b 总估时 = 0.5+1+0.5+1+0.5+6~10+1+0.25+0.5+0.25+0.5+0.25 ≈ 16–21 人天**（含调试余量 3–5 天）。
**B1a 总估时 ≈ 10–15 人天**。**B0 ≈ 4–7 人天**。

### 4.10 失败处理、重启与红线

- **不允许的副作用**：不得让 mini-init 调用 `reboot()`/写 misc/触发 bootfail
  （与现有 preinit 一致：drop CAP_SYS_BOOT、preinit 的 reboot_trap 兜底）。
  B1a 子 namespace 内的 H7 init 同样要 drop CAP_SYS_BOOT 后再 fork。
- 服务崩溃：非 critical → 指数退避重启（1s/2s/4s，最多 5 次后标记 failed 继续）；
  critical（samgr/hdf_devmgr/foundation/appspawn）→ 同样 restart，但**不 reboot**；
  M5 阶段只要看到失败就写 runner.log + kmsg，供离线分析。
- 服务卡死：M0–M5 不做超时 kill（H7 服务初始化可能 >60s，如 BMS 扫描），
  只记录"启动后 Ns 未见到 bootevent"。
- 日志：`/cache/h7-bringup/runner.log`（文本 ring）+ `/dev/kmsg`（`[MINIRUN]` 前缀）+
  假 hilog 抓取（服务自己的 HiLog 走 `/dev/unix/socket/hilogInput`，preinit 的 catcher
  已能把二进制帧落盘 `/cache/h7-bringup/hilog.bin`）。三者互补，确保实机一次启动拿到
  足够证据。

---

## 5. 最小服务启动清单（摘要）

完整表（含每步验证方法与失败分类）见 `service-start-list.md`。最小集合与顺序：

```
P0 ueventd            (/system/bin/ueventd,              uid ueventd)
P1 samgr              (/system/bin/samgr,                uid samgr)              ← 第一个硬里程碑
P2 hdf_devmgr         (/system/bin/hdf_devmgr,           uid hdf_devmgr)
   hdf_ext_devmgr     (/system/bin/sa_main + profile,    uid hdf_ext_devmgr)     ← 可按需
   composer_host      (/vendor/bin/hdf_devhost -i 12,    uid composer_host)      ← 图形栈依赖，DBY 侧需替换/移植
   allocator_host     (/vendor/bin/hdf_devhost -i 11,    uid allocator_host)
P3 render_service     (/system/bin/render_service,       uid graphics)           ← 需要 composer HDI + GPU
P4 foundation         (/system/bin/sa_main /system/profile/foundation.json, uid foundation)
P5 appspawn           (/system/bin/appspawn ... ,        uid root)   socket AppSpawn
P6 multimodalinput    (/system/bin/sa_main + profile,    uid input)              ← 交互用，可选
P7 param_watcher / storage_manager / hiview / accesstoken_service（支撑，可选）
```

每个服务的 cfg 字段、sockets、参数、caps、观测证据、失败原因分类见
`service-start-list.md`；可直接用于生成 `services_min.h` 的机器可读来源是
`data/h7-service-tables.json`。

---

## 6. 验证方法

### 6.1 离线（不需要实机）

> **已实际执行并通过**：`scripts/verify_offline.py`（输出 `data/offline-verify.txt`）：
> 最小链 15/15 个服务的可执行文件在供体树中存在、`readelf -d` 的全部 NEEDED
> 共享库可经 ld-musl namespace 搜索路径解析（ueventd 4、samgr 23、hdf_devmgr 7、
> render_service 7、foundation 8、appspawn 11、hiview 20…）、uid/gid 全部可在供体
> passwd/group 解析、19 个 bootevent 清单齐全 → **errors=0 warnings=0**。
> 其余离线检查项（对后续 B0/B1 实现仍建议执行）：
1. 服务表完整性：`python3 scripts/gen_service_table.py` → 最小链 15 个条目无 missing；
   全量 343 服务、19 个 bootevent 与供体一致。
2. ELF 依赖闭合：对每个最小服务的 `readelf -d` NEEDED 列表，逐一确认在
   `/usr/{system,vendor,chip_prod,sys_prod}/lib64` 与 `ld-musl-namespace` 搜索路径中存在
   （脚本建议：`scripts/check_elf_deps.py`，B0 实现时补）。
3. 设备节点依赖：按 `scripts/donor-survey4.txt` 的 `/dev` 字符串清单，
   对照 preinit 已建节点 + ueventd.config，输出缺失清单（graphics 相关 mali0 必然缺失，
   记为"图形栈依赖，不阻塞 M5"）。
4. 服务表 socket 解析：确认 `/dev/unix/socket/<name>` 名字与 cfg 一致、
   权限/uid/gid 可映射到 H7 passwd/group（`/system/etc/passwd|group`）；
   uid 不存在会导致 setuid 失败，必须离线核对（survey2 §17 已给出核心 uid）。
5. 目录准备表：从供体 job 抽取 mkdir/chown/chmod，与 §4.3/§5 对照，保证没有遗漏
   服务启动必需的 /data 子目录（如 samgr 的 `/data/samgr 0740 samgr：samgr`）。

### 6.2 实机（每阶段应观察什么）

不允许"看到进程"就算通过；每个里程碑要求 **进程 + param + socket/内核日志 三选二**：

| 里程碑 | 必须观测 | 辅助观测 |
|---|---|---|
| M0 runner/param 可用 | `/cache/h7-bringup/runner.log` 有启动记录；`/dev/unix/socket/paramservice` 可 connect；`param get const.product.name` 有值 | `/proc/<initpid>/fd` |
| M1 samgr | `ps` 里 samgr 常驻；param `bootevent.samgr.ready=true`；samgr 的 `/proc/<pid>/fd` 含 `/dev/binder` | hilog 里 samgr 的 SA 注册日志 |
| M2 hdf_devmgr | param `bootevent.hdf_devmgr.ready=true`；`/dev/hdf` 或 `/proc/hdf` 出现 | hdf_devmgr 的 `/vendor/etc/hdfconfig` 加载日志 |
| M3 render_service | param `bootevent.renderservice.ready=true`；进程存活 | 若失败：hilog 是否出现 composer connect 失败（→ 图形栈问题） |
| M4 foundation | param `bootevent.bms.main.bundles.ready=true`（可能 10–60s）；`bootevent.appfwk.ready=true`；`bootevent.wms.ready=true` | foundation 进程 fd 里 binder/ashmem 等；hidumper 查 SA 401/4606 |
| M5 appspawn + SceneBoard | `bootevent.appspawn.started=true`；`/dev/unix/socket/AppSpawn` 可 connect；`ps` 出现 `com.ohos.sceneboard`（或 launcher 相关进程）；param `bootevent.launcher.ready=true` | `bootevent.boot.completed=true`；窗口/合成日志 |
| M6 桌面帧上屏 | 面板出现 SceneBoard 画面（fb/drm 截图非纯色/非日志页） | DRM 原子提交日志、render_service 合成日志 |

**每次实机的最小证据包**（沿用主线 harness）：
`/cache/h7-bringup/{runner.log,hilog.bin,h7-kmsg-ds.txt,h7-snap-ds.txt}` +
`param get` 批量回读 + 屏幕快照。这样即使一次启动失败，也能离线判定卡在哪个 P 阶段。

### 6.3 失败分类（决定下一步动作）

- **A 类（路线可行性问题）**：samgr 起来但 binder 打不开 / param 服务不可用 /
  典型服务在 runner 下崩在 pre-init（比 init 下更早）。→ 先排除环境问题，
  若 2–3 次测试仍复现，说明 B0 依赖面判断错误，需回主/切 B1a。
- **B 类（服务自身依赖问题）**：samgr 常驻但 hdf_devmgr/render/foundation 卡在 HDI/设备缺失。
  → 这些是 H7 供体与 DBY 硬件差异（图形/输入/传感器），**不是 init 路线问题**，
  记入图形栈工作流，继续推进其他服务。
- **C 类（顺序/参数问题）**：某个服务因 bootevent/param/目录缺失失败，
  可由 runner 补写 param/补目录解决。→ 属于 B0/B1 实现工作量，按表迭代。

---

## 7. 与主线对比与切换判据（摘要）

完整分析、人天/测试次数分配、决策树见 `switch-criteria.md`。核心结论：

- **主线（修 H7 init）仍是第一优先级**：它一旦修通，所有 283 个 cfg 服务与 job 语义全部
  免费得到，M5 之后直接复用 H7 的 ready/依赖链。主线当前卡点已被 task-8 缩小到
  "parse 阶段写入 SERVICE_ATTR_INVALID 的具体代码点"，属于**可能一次实机就通**的类型。
- **B0 是低成本的"对冲保险"**：4–7 人天、6–10 次测试即可独立验证到 M5 的一半以上；
  即使主线最终修通，B0 的服务表/启动原语/就绪判据也能反哺主线调试（例如把服务
  在 runner 下启动成功 vs init 下失败的对比，直接定位 init 的差异）。
- **切换判据建议值**：主线在 ServiceStart invalid 这一门槛上再投入
  **N = 8 次实机测试（约 2 个工作日，按当前 ~6 分钟/次 + 分析时间）** 仍无法让
  samgr 常驻 → 切 B0。若中途确认根因必须"打补丁改 H7 init 二进制且 2 天内不可落地"
  → 提前切 B0（不必等满 8 次）。
- **不要直接切 B1b**：B1b 的 param 工作区 ABI 风险可能让投入全部作废；
  B1a 是折中（10–15 人天）。
- **两条 init 路线都不解决图形瓶颈**：launcher 上屏需要独立的图形栈工作流
  （15–40 人天，风险独立），因此 init 路线的验收点定义为 **M5**。

---

## 8. 风险登记表

| # | 风险 | 等级 | 触发判据 | 缓解 |
|---|---|---|---|---|
| R1 | **图形 HDI 缺失**：H7 `composer_host` 是 Kirin 显示 VDI，DBY msm_drm 无法直接驱动；`render_service` 还写死 `/dev/mali0` | **高** | M3 失败且 hilog 出现 composer connect 失败 | 独立图形栈工作流（composer HDI 重写或 render_service 后端适配）；M0–M2/M4–M5 不受阻 |
| R2 | param 工作区 ABI（B1b） | 高 | 自建 client 读 param 全空/崩溃 | 优先 B1a；B1b 先做 ABI 探针 |
| R3 | H7 init 的隐藏副作用（LD_PRELOAD 只对动态库生效、init 是静态程序自身不 kick dog） | 中 | >300s 出现 watchdog 复位 | M5 观测窗口内可接受；长稳测试前补 kick 或 stub 时钟/critical |
| R4 | SELinux 策略加载（已 stub）导致部分服务 getenforce 失败/拒绝 | 中 | 服务初始化日志大量 permission denied | 已有 stub 方案；必要时 LD_PRELOAD 拦截安全函数 |
| R5 | hilogd 复位（ROUND23 已锁定） | 中 | 启动 ~18s 复位 | 保持 hilogd 禁用 + 假 hilog catcher |
| R6 | 服务对 fd_holder/control_fd 的隐式依赖 | 低 | 核心链崩溃在 IPC 初始化 | survey5 已确认核心 5 服务不 import；M6 再视需要补 |
| R7 | 测试预算（用户要求减少重启） | 中 | — | B0 每轮可验证多个里程碑（多验证点 harness，见 task-11）；离线分析优先 |
| R8 | 时间窗（主线可能很快修通） | 中 | 主线 8 次内通过 | B0 只写设计/少量代码，主线优先；任何时刻主线通即停备用线 |

---

## 9. 下一步最小动作清单（建议 Lead 采纳的执行顺序）

1. **（0.5 天，离线）**：把 `scripts/gen_service_table.py` 的产出固化为
   `services_min.h`（15 个服务，字段见 §4.4），写 B0 runner 骨架（freestanding，
   复用 preinit syscall wrapper）：只做 P0 ueventd + P1 samgr。
2. **（0.5 天，离线）**：写 M1 验证脚本（进程/param/socket/kmsg 四项判据），
   与 task-11 的 harness-v2 对接（单镜像多点探测）。
3. **（1 次实机）**：B0/M1 镜像——H7 init 保留但 mask 服务 cfg；runner 拉起 ueventd+samgr。
   成功 → 证明绕过路线成立；失败 → 按 §6.3 分类，最多再试 2 次。
4. **（并行）** 主线继续按 task-8 的根因修 init；两条线共用 harness 与证据包。
5. **（M2–M5 迭代）**：按 `service-start-list.md` 逐阶段推进，每阶段 1–2 次实机，
   同时把图形栈（R1）拆给独立工作流（composer HDI / render back-end / 输入）。
6. **只在 B0 出现 A 类失败或 init 副作用不可控时**，启动 B1a（10–15 人天）。

---

## 附录 A：本设计中引用的关键文件

- 供体 cfg/服务表：`data/h7-service-tables.json`（343 服务 / 350 定义 / 283 cfg / 19 bootevent）
- 服务表生成器：`scripts/gen_service_table.py`、`scripts/dump_minimal_specs.py`、`scripts/dump_bootevents.py`、
  `scripts/verify_offline.py`（离线预检，本次结果为 errors=0/warnings=0，输出 `data/offline-verify.txt`）
- 供体扫描证据：`scripts/donor-survey.txt` ~ `donor-survey5.txt`、`scripts/param-ipc-survey.txt`、
  `scripts/toolchain-check.txt`、`scripts/minimal-specs-dump.txt`
- OH 参考源码：`work/openharmony-init-reference/services/init/*`、
  `services/param/linux/*`、`services/modules/bootevent/bootevent.c`、
  `interfaces/innerkits/socket/init_socket.c`、`interfaces/innerkits/control_fd/*`、
  `services/init/standard/init_control_fd_service.c`、`services/init/init_service_socket.c`
- 现有 preinit 实现：`work/boot-image/h7/h7_preinit_v62.c`（及其 v63 后继）
- 主线证据：`outputs/reports/H7-ROUND23..29*.md`、`outputs/reports/H7-BRINGUP-MILESTONE-20261108.md`、
  `work/userspace-audit/evidence/init-re/init-servicestart.ann.txt`
- 内核侧核查：`outputs/kernel-h7-port/kernel-patch-report.md`（§8 `/dev/__parameters__`；
  binderfs vs legacy binder 配置差异）
- 并行任务产出（写作时仍在进行）：`work/lead-analysis/init-service-rootcause/`（task-8）、
  `work/lead-analysis/desktop-chain/`（task-9）、`work/lead-analysis/kernel-gap/`（task-10）、
  `work/harness-v2/`（task-11）
