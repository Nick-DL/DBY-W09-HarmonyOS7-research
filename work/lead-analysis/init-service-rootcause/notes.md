# H7 init 服务被标 SERVICE_ATTR_INVALID 的根因分析（task-8）

日期：2026-11-08
分析对象：H7 供体（WKI-W10, 207.0.0.109(SP6), KirinT93B）第二阶段 init
`/system/bin/init`，sha256 `a2d9c09eb841675c39086d7fb6f8769cc9be13099c50c4ed6e05eb1f59c03372`
（与 WSL 挂载的供体 `/var/tmp/w10sys/system/bin/init` 完全一致，已核验）。
证据目录：`work/lead-analysis/init-service-rootcause/`（脚本 + 反汇编 + 上下文提取）。
约束：本会话未接触实机，以下结论均来自二进制静态分析 + 供体配置 + 已归档的 ds68 运行日志
（`outputs/candidate-h7-ds68/68_h7-kmsg-ds.txt`）。

---

## 0. 结论速览（TL;DR）

1. **INVALID 不是解析阶段设置的。** H7 init 的 `ParseOneService` 在所有字段解析失败
   （uid/gid/setuid/cgroup/sandbox/ondemand/critical+ondemand 冲突）时只打日志并返回 -1，
   `ParseAllServices` 打 `Service error %s parse config error.`、把 `lastErrno` 置为
   `INIT_ECFG(3)`，**服务对象仍留在服务表中，attribute 保持 0**——不会置 INVALID。
2. **整个 init 二进制中只有 3 处会置 `SERVICE_ATTR_INVALID`(bit0)**（见 §2）：
   `ServiceStart` 内联的 `IsServiceInvalid`（stat 失败）、`CheckOndemandService`
   （console 服务 /dev/console watch 失败）、`StopAllServices`（按 flags 批量置位）。
   因此 `ServiceStart invalid:samgr` 这条日志出现时，bit0 **是更早的一次运行期操作留下的**，
   且该位一旦置上**没有任何恢复路径**（后续每次 start 都直接 "invalid"）。
3. 唯一能“静默”批量产生这种状态的路径是 **init 自己的启动批次**：`TriggerServices` 在
   `PostInitTriggers` 阶段会对 boot/normal 服务各调用一次 `ServiceStart`。第一次调用若
   `stat(pathArgs.argv[0])` 失败，就永久置 INVALID 并打 `ServiceStart pathArgs invalid,
   please check <svc>,<path>`；之后我们手动/param 触发的第二次 start 就只能看到
   `ServiceStart invalid:<svc>`。
4. **本次环境已证实 `/system` 运行期视图与镜像内容不一致**：供体镜像里
   `/system/bin/hwnffserver` **确实存在**（12784B），但 ds68 运行时 init 的
   `stat("/system/bin/hwnffserver")` 失败了（日志 `ServiceStart pathArgs invalid, please
   check hwnffearly,/system/bin/hwnffserver`）。这就是“首批 stat 失败”的直接证据级别现象。
   → 根因定位方向应从 “cfg schema/解析” 转向 **chroot(overlay /usr) 根下 /system 路径的
   stat 可见性（含 SELinux 标签/挂载视图）**。
5. 交付建议：① 先修日志（unlink `/dev/kmsg` 再 exec，见 §5.1）以抓到首批 `pathArgs invalid`
   证据；② 用**全新名字**的测试服务（h7test，不与 boot 批次重名）验证 fork 能否成功——一旦
   h7test 能 fork，即证明 samgr 只是被“首批 stat 失败”污染；③ 修 `fstab.qcom` 缺失、
   恢复 `mksandbox system` 等环境缺陷（§5）。

---

## 1. 关键二进制事实（H7 init，基址 0）

### 1.1 Service 结构与 attribute 偏移

- `Service.attribute` 在**偏移 0x1c**（`ldr w8,[x19,#0x1c]` / `str w8,[x19,#0x1c]`）。
- `SERVICE_ATTR_INVALID = 0x001`（bit0）。`ServiceStart` 开头即：
  ```
  0x5d32c  log "[%s:%d]ServiceStart starting:%s"      (init_common_service.c:711)
  0x5d348  ldr w8,[x19,#0x1c]
  0x5d34c  tbnz w8,#0x0, 0x5d4d8        ; bit0 已置 → invalid 分支
  0x5d350  and w8,w8,#0xfffffff3        ; 清 NEED_RESTART|NEED_STOP
  0x5d360  str w8,[x19,#0x1c]
  0x5d37c  ldr x0,[argv[0]] ; 0x5d380 bl stat@plt
  0x5d384  cbnz w0, 0x5d538            ; stat 失败
  ...
  0x5d4d8  log "ServiceStart invalid:%s"                (line 673)
  0x5d51c  log "IsServiceInvalid falied: %s"            (line 713，H7 新增)
  0x5d554  ldr w8,[x19,#0x1c] ; 0x5d558 orr w8,w8,#0x1 ; 0x5d55c str
           ; ← stat 失败时在这里**置 INVALID**（仅当路径不是 "/data/" 开头时置位）
  0x5d538  ldr x0,[argv[0]] ; 0x5d540 "/data/" ; 0x5d54c strncmp(...,6)
  0x5d560  mov w8,#4 → str w8,[x19,#0x124]  ; lastErrno = 4 (INIT_EPATH)
  0x5d580  log "ServiceStart pathArgs invalid, please check %s,%s"  (line 683)
  ```
  复现：`work/userspace-audit/evidence/init-re/init-servicestart.ann.txt`（已带全部字符串/
  调用注释）；原始段见本目录 `init-servicestart.ann.txt`。
- 另有 `ServiceStart pathArgs is NULL:%s`（line 708）：`pathArgs==NULL || count<=0` 时走这里，
  **不会置 INVALID**——可用来区分“路径根本没解析出来”与“路径 stat 失败”。

### 1.2 全二进制中 INVALID(bit0) 的置位点：仅 3 处（穷举验证）

扫描方法（脚本 `analyze_invalid.py`、`scan_attr_writes.py`、`scan_attr_copies.py`）：
- 在 124,894 行完整反汇编中枚举所有 `[xN,#0x1c]` 的 load/store（56 处），逐条回溯前置指令；
- 枚举所有奇数掩码 `orr`（16 处）与 `bfi ...,#0x0,#0x1`（0 处）。

结果（服务 attribute 语义相关）：
| 地址 | 所属 | 作用 |
|---|---|---|
| `0x5d558` | ServiceStart → IsServiceInvalid | stat 失败 → `attribute |= 0x1`（**唯一“踩坑”点**） |
| `0x5de60` | CheckOndemandService | console 服务（/dev/console watch 失败，debug 模式）→ `|= 0x1` |
| `0x63b5c` | StopAllServices 循环 | `attribute |= (arg & 0x1)`，仅当命令 `stopAllServices` 以 INVALID flags 调用（init.reboot.cfg 的 reboot job） |

其余 53 处写 `[..,#0x1c]` 全部来自解析器给各字段置位/清位：
`ONCE 0x2`(0x60ca8)、`IMPORTANT 0x10`(0x60d40)、`CRITICAL 0x20`(0x60e84)、`CONSOLE 0x80`(0x60f80)、
`ONDEMAND bit11`(0x61688 bfi)、`PERIOD 0x8000`(0x614f8)、`KMSG 0x4000`(0x61034)、
`NOTIFY_STATE 0x1000`(0x61034)、`MODULE_UPDATE 0x2000`(0x610e8)、`SETUID 0x10000`(0x61a10)、
无沙箱 → `WITHOUT_SANDBOX 0x800` 的清/置(0x61390/0x6179c/0x617b4) 等。
**没有任何解析分支会置 bit0。**

### 1.3 解析失败的真实语义（H7 与 6.1 源码一致）

`ParseOneService` 起始：`0x60860`；字段解析顺序（已解析出返回地址处的 JSON 键字符串）：
`path`(0x10733) → `uid`(0x13155) → `gid`(0x13379) → `critical`/`importance`/`once` →
`setuid`(0x13127) → `ondemand`(0x12f2d) → `sandbox` → `period` → `writepid` → `file` →
`bootevents` → …；字段失败统一跳 `0x60974`：
```
0x60974  bl StartupLog   ; "Failed to get <field> for service %s"（各字段一条）
0x60978  mov w0,#-1 ; 0x6097c 收栈返回          ; ← 仅返回 -1，不写 attribute
```
`ParseAllServices`（`0x62100` 起）在 `ParseOneService` 返回非 0 时：
```
0x626b4  log "Service error %s parse config error."
0x626e0  mov w8,#3 ; str w8,[x27,#0x124]    ; lastErrno = 3 (INIT_ECFG)
0x626e8  b 0x62504                          ; 继续下一个服务，服务保留在服务表
```
命令 `start <svc>` 失败时由 `init_service_manager.c:1348` 打 `Service %s start failed!`
（ds68 中 batterycare/hwnffearly 都可见该行）。

**结论：解析失败的后果是“服务带默认属性留在表里、lastErrno=3”，不是 INVALID。**

### 1.4 启动批次（为什么“第一次”会 stat 失败）

H7 `PostInitTriggers` 会对 `START_MODE_BOOT` / `START_MODE_NORMAL` 服务各跑一次
`TriggerServices`（调 `ServiceStart`）。因此：
- `start-mode: boot` 的服务（samgr、hdf_devmgr）在 ReadConfig 后**自动**被尝试一次；
- 若这次 `stat` 失败 → **第一次**打 `pathArgs invalid` 并永久置 INVALID；
- 之后我们通过 param/`start samgr` 再触发 → 只看到 `ServiceStart invalid:samgr`。

这正好解释 ds69 的日志顺序；也解释为何 `batterycare_service`（ds68 32.6s 手动触发）一上来
就 invalid：它在此之前已被启动批次（或其它更早的启动流程）尝试并 stat 失败一次。

**最关键的实证**：ds68 中 `hwnffearly` 的启动日志是
`ServiceStart pathArgs invalid, please check hwnffearly,/system/bin/hwnffserver`，
而供体镜像 `/var/tmp/w10sys/system/bin/hwnffserver` **存在且可读（12784B）**。
所以运行期 chroot(overlay /usr) 根下的 `/system/bin/*` stat 视图与镜像内容不一致——
这是“首批 stat 失败”的根，也是 samgr/hdf_devmgr/batterycare 被污染的根。

---

## 2. 供体 cfg / sandbox / 账户核查结果（供体确实齐全）

| 项目 | 结果 |
|---|---|
| `/system/etc/init/samgr_standard.cfg` | 存在；samgr: path `/system/bin/samgr`，uid samgr，gid [samgr,system,readproc,data_reserve]，`critical[1,1,60]`，`importance -20`，`writepid /dev/memcg/perf_sensitive/cgroup.procs`，`file /dev/kmsg rd 0660 root system`，`bootevents bootevent.samgr.ready`，`secon u:r:samgr:s0`，`start-mode boot` |
| `/system/etc/passwd` / `group` | **samgr:5555、system:1000、hdf_devmgr:3044、batterycare_service:6268、readproc:3009、data_reserve:1065、root:0 全部存在**；只有 `watchdog_service` 用户缺失（而 watchdog.cfg 已被 neutralise，不参与） |
| `/system/etc/sandbox/` | 存在：`system-sandbox.json`(4307B)、`chipset-sandbox.json`(3815B)、`appdata-sandbox.json`、`appdata-sandbox-isolated.json`、claw 模板 2 个 |
| `/system/etc/seccomp/` | **不存在**（H7 不需要该目录：过滤器是 `/system/lib64/seccomp/lib*_filter.z.so`，init 里字符串 `lib64/seccomp/lib...` 已确认为该路径） |
| `const.sandbox` | `/system/etc/param/ohos.para:10 const.sandbox=enable` → H7 认为沙箱开启 |
| 62 个 cfg 带 `"sandbox":0`（58+6），samgr 无 sandbox 字段 | 解析器对缺失 sandbox 也会走 `GetServiceSandbox` 默认分支，未见置 INVALID |
| `/system/bin` 关键文件 | `samgr` 790168B、`sa_main` 29384B、`hwnffserver` 12784B、`init` 均存在 |
| 最大 cfg 文件 | `hitrace.cfg` 53254B、`init.sched.cfg` 46054B（与 preinit 里 32KB 单次读截断风险相关；见 §5.4） |

`hdf_devmgr.cfg` 与 samgr 类似：path `/system/bin/hdf_devmgr`、uid/gid、`start-mode boot`、
`critical [1,4,60]`、bootevents。→ 与 samgr 同属 boot 批次，被同一次首批 stat 失败污染。

---

## 3. 为什么 cfg 里的 sandbox 字段不是根因（排除项）

- 解析路径 `0x61510` 读 `"sandbox"`，失败时打 `Failed to get sandbox for service %s`
  （`0x61574`）并返回 -1，**不置 INVALID**；服务仍会保留。
- 若真是 sandbox 解析失败，手动 `start samgr` 会先打 `starting:` 再走 stat（或直接 fork），
  出现的是 `start failed!`/其他错误，而不是 `invalid:`。
- `IsEnableSandbox()` 只读 `const.sandbox`/`sandbox-root` 等参数字符串，不遍历服务写 attribute
  （全二进制或扫描已覆盖：sandbox 相关函数内无 `[svc,#0x1c]` 的 bit0 写）。
- 同理 uid/gid 缺失（实际不缺失）→ 会走 `Failed to get uid/gid for service` 路径，is not INVALID。

---

## 4. `h7test` 自定义 cfg 未被解析的机制（与主根因分开）

ds70（v62）现象：设置 `h7.start.test` 后**无任何 `ServiceStart`/start 日志**。
二进制机制上最可能的两条（按概率排序）：
1. **H7 的 ParseInitCfg 是“服务先解析、job 后解析/遇错中止”**：`ParseOneService`/`ParseAllServices`
   对同一 cfg 文件返回错误时，该文件后续内容（jobs）可能整体丢弃 → 同文件内
   `param:h7.start.test=*` job 根本没注册，param set 自然无任何反应（连 “cannot find service”
   都不会有）。
   → **对策：把手动测试的 job 与 service 拆到两个 cfg 文件**，job 文件只含 jobs，服务文件只含
   services；这样即使服务 schema 有问题，job 仍在，param 触发可打印 “start <svc>” 失败原因。
2. h7test 服务条目本身字段解析失败（例如 H7 对某些字段有更严格约束/期望数组或字符串类型），
   导致同一文件 job 被跳过；但 parse 失败时服务仍在表中，一旦 job 注册成功就会看到
   `ServiceStart starting:h7test`。
   v63 已按 samgr schema 补齐（critical/importance/uid/gid/writepid/file/bootevents/secon/
   start-mode），仍建议保留“最小 schema 对照实验”（见 §6 验证矩阵）。

注：`h7test` 用 `start-mode":"condition"`（v62）理论上不会进入启动批次；但 ds70 连
`starting:` 都没有，因此问题在 cfg/job 注册层，而非启动批次。

---

## 5. 可落地的修复清单（按优先级）

### 5.1 先把日志修好（否则无法确认首批失败——最高优先级，成本最低）
task-6 已定位：wrapper 预先创建了 `/dev/kmsg`，使 H7 init 的 `LogInit()` 走
`mknod` 返回 EEXIST → 跳过 `OpenLogDevice()` → **INIT_LOG 丢弃**。
- 修复：exec 第二阶段 init 之前 `unlink("/dev/kmsg")`（保留 kick/logger 自己已打开的读 fd，
  不影响日志采集）；或在 dev tmpfs 里完全不预创建 kmsg。
- 预期看到的新日志：`ServiceStart starting:samgr` 之前的一条
  `ServiceStart pathArgs invalid, please check samgr,/system/bin/samgr`（由启动批次产生）——
  这将是“首批 stat 失败”的直接证据。

### 5.2 证明 /system 路径视图问题并修正（根因层）
在 preinit 里（chroot 前）对同一 overlay 视图做自检并记日志：
```
stat("/usr/system/bin/samgr")            → 预期 ok
stat("/usr/system/bin/hwnffserver")      → 预期 ok
open("/usr/system/etc/init/samgr_standard.cfg") → 预期 ok
```
另在 **chroot(/usr) 之后、exec init 之前**用 fork 的子进程做同样自检
（`/system/bin/samgr` 等），把结果写 /cache。若 chroot 前后结果不一致 →
定位到 chroot/overlay 的路径解析差异。
重点排查项：
- overlay 根 `/usr` 的 `/system` 目录 xattr/SELinux label（tmpfs upper 与 erofs lower 的
  `security.selinux` 差异；H7 init 在 loadSelinuxPolicy 之后才 ReadConfig/启动批次，
  enforcing 下 overlay merged dir 的 label 可能导致 `search`/`getattr` 被拒）；
- 内核 overlayfs 版本（4.19）对 lower EROFS 的 `userxattr` 支持；
- preinit 里是否对 `/usr/system` 做过异常 copy-up/覆盖。
若确认是 SELinux：把 init 启动批次前 `setenforce 0` 不可取（H7 需 enforcing）；正确做法是
preinit 里给 overlay 根/关键目录执行 `setxattr security.selinux`（用 H7 策略里的
`u:object_r:rootfs:s0`/`system_file:s0` 标签），或在 `/system/etc/selinux` 覆盖策略中放行。

### 5.3 消除“粘性污染”，让服务可恢复（工程修复）
H7 的 INVALID 是永久位，无清除接口。两个可行手段：
1. **规避**：不要在 stat 视图稳定前触发 boot/normal 批次。可在 preinit 中把
   `/system/etc/init/*.cfg` 的 `start-mode` 从 `boot` 改为 `condition`（文本处理，
   与现有 strip/neutralise 同一机制），ReadConfig 后由 param 触发器统一拉起——这样
   第一次 ServiceStart 发生在环境稳定后。
2. **重挂/重试**：若只需让 samgr 跑起来，用自定义 cfg 定义**新名字**服务
   `h7test path=["/system/bin/samgr"]`（start-mode condition），首次 start 即干净 attempt；
   失败会打 `pathArgs invalid`/`start failed!` 而非 `invalid`，立刻区分根因。

### 5.4 已发现的其它环境缺陷（一并修，避免误判）
1. **fstab 硬件名错**：ds68 日志实测 `hardware=qcom` → H7 找 `/vendor/etc/fstab.qcom`
   （不存在，err=2）→ 后续 `Failed to get misc path`。H7 该用 KirinT93B。
   修复：在 vendor 视图提供 `/vendor/etc/fstab.qcom`（内容用 H7 的
   `/vendor/etc/fstab.KirinT93B` 的 fstab 行，或最小 fstab），或 overlay
   `/system/etc/param/ohos.para` 里补 `ohos.boot.hardware=KirinT93B`
   （注意 cmdline 优先级，必要时在 preinit 的 `/proc/cmdline` 里注入 androidboot.hardware）。
   这会影响 `mount_fstab_sp`、`/data`、misc 等，是服务真正跑起来的前置条件之一。
2. **`mksandbox system` 被 patch_init_cfg 删掉**：H7 沙箱根/sandbox 配置初始化缺失。
   `const.sandbox=enable` 时建议**恢复 mksandbox system**，只继续屏蔽 chipset 侧
   （chipset sandbox 会等 40s，是 init 卡住的历史原因；system 侧 mksandbox 很快）。
3. **`start watchdog_service` 被删** + watchdog 用户缺失：维持删除即可；
   `watchdog_service` 用户不存在于 passwd，反证不要恢复该行。
4. **preinit 中 `override_cfg_drop`/`patch_init_cfg` 的 32KB 单次读截断**
   （`static char buf[32768]; read(…,32767)`）：`hitrace.cfg` 53254B、`init.sched.cfg`
   46054B 若被重写会截断成非法 JSON → 该 cfg 被跳过（不置 INVALID，但会掩盖问题）。
   若后续需要重写所有 cfg，改为分块读写。
5. `/dev/__parameters__`、`/dev/cgroup`、`/dev/memcg` 等：task-6 已证 param 服务可工作；
   但 samgr 的 `writepid=/dev/memcg/perf_sensitive/cgroup.procs` 与 `file=/dev/kmsg`
   需要设备存在，若启动批次时 `/dev/memcg` 未挂，可能影响 fork 后 setup（不是 INVALID 源）。

---

## 6. 最小验证矩阵（下一轮实机，1 张镜像 4 个实验）

共用：exec 前 `unlink("/dev/kmsg")`（§5.1）；注入下面 4 个独立 cfg，全部为
`"jobs"` 或 `"services"` **单独文件**（避免同文件互相拖累）：
```
/svc-a.cfg: {"services":[{"name":"h7t_a","path":["/system/bin/param"],"start-mode":"condition"}]}
/svc-b.cfg: {"services":[{"name":"h7t_b","path":["/system/bin/samgr"],"uid":"samgr","gid":["samgr","system","readproc","data_reserve"],"start-mode":"condition"}]}
/job-a.cfg: {"jobs":[{"name":"param:h7.a=*","condition":"h7.a=*","cmds":["start h7t_a"]}]}
/job-b.cfg: {"jobs":[{"name":"param:h7.b=*","condition":"h7.b=*","cmds":["start h7t_b"]}]}
```
触发顺序（间隔 10s，便于日志定位）：
1. `param set h7.a 1` → 期望 `ServiceStart starting:h7t_a` +（fork 成功则 `started info`）。
   若出现 `pathArgs invalid …/system/bin/param` → 说明 `/system/bin` 全部不可 stat（路径视图问题）；
   若 fork 失败于 param 自身→ 说明路径 OK，问题在 samgr 特例/启动批次污染。
2. `param set h7.b 1` → 期望 `ServiceStart starting:h7t_b`；若 invalid → 不是解析问题而是
   运行期污染（全新名字不可能被更早批次碰过，反而说明还有第三种置位路径，需回看
   `$3` 的 StopAllServices/console 分支）。
3. `param set h7.start.samgr 1`（旧 job）→ 期望仍 invalid；对比 2 的结论即可闭环。
4. 同时在 preinit 记录 `/proc/1/mounts`、`/proc/1/fd`、preinit 侧 `/usr/system/bin/*` stat 结果。
判定：
- 若 h7t_a、h7t_b 均 `starting` 且 fork 出进程 → **根因确认为“旧服务在启动批次被 stat 失败
  污染”**，修复方向为 §5.3（消除首次批次）+ §5.2（修路径视图）。
- 若 h7t_b 也 invalid → INVALID 另有来源，优先检查是否发生了 `stopAllServices`（init.reboot.cfg
  的 reboot/suspend job）或 console 分支（dump 全量日志后 grep `StopAllServices stop service`）。

---

## 7. 证据文件索引（本目录）

| 文件 | 内容 |
|---|---|
| `notes.md` | 本报告 |
| `init-servicestart.ann.txt` | ServiceStart/IsServiceInvalid 全反汇编 + 字符串注释 |
| `init-service-invalid-xrefs.txt` | 全二进制所有 invalid/uid/gid/sandbox/setuid 等字符串 xref 上下文 |
| `init-attr-writes-context.txt` | 56 处 `attribute[0x1c]` 写入的函数归属/字符串/调用 |
| `init-attr-invalid-candidates.txt` | 候选 bit0 置位点（含 `orr #1` 精确位置） |
| `init-orr-1-sites.txt` / `init-orr-odd-mask.txt` | 全二进制 `orr #1` / 奇数掩码 OR 位置 |
| `init-parse-dumps.txt` / `init-parseservice.ann.txt` | ParseOneService / ParseAllServices 关键段反汇编 |
| `init-63b50-raw.txt` | StopAllServices（0x63230 起）批量置位 `attr|=flags` 的证据 |
| `init-parsecfg.ann.txt` | trigger_processor.c 解析 jobs/cmds 证据 |
| `init-sandbox-probe.txt` | sandbox 相关字符串/属性位（period/without_sandbox）核对 |
| `analyze_invalid.py` / `scan_attr_writes.py` / `scan_attr_copies.py` / `attr_write_context.py` / `attr_writes_compact.py` / `resolve_fields.py` | 可复现上述扫描的脚本 |
| `probe*.sh` | 供体挂载/cfg/passwd/sandbox 取证脚本（可重跑） |

复现二进制证据：
```bash
# WSL: 挂载供体 system.img
mountpoint -q /var/tmp/w10sys || mount -t erofs -o loop,ro work/wki-w10/W10-base/system.img /var/tmp/w10sys
# 反汇编（已归档完整版本 /mnt/d/.../work/userspace-audit/work-disasm/init.dis.txt）
llvm-objdump -d --no-show-raw-insn work/userspace-audit/elf/system/bin/init > /tmp/init.dis
# 关键地址复核
llvm-objdump -d --no-show-raw-insn --start-address=0x5d2f0 --stop-address=0x5d5a0 work/userspace-audit/elf/system/bin/init
```

## 8. 置信度与未决点（诚实声明）

- **高置信（二进制穷举验证）**：INVALID 生命周期、解析失败不置位、3 个置位点、
  ServiceStart 的 stat→置位→二次 invalid 语义、字段解析顺序、服务解析失败后仍留表。
- **高置信（供体/日志核对）**：cfg 与 sandbox/账户文件齐全；`/system/bin/hwnffserver` 存在
  但运行期 stat 失败（ds68 日志）。
- **中置信（行为推断）**：samgr/hdf_devmgr/batterycare 的 INVALID 来自启动批次的首次
  stat 失败；ds68 日志缺少首批 `pathArgs invalid` 是因为 kmsg 日志不完整（task-6 的
  `/dev/kmsg` EEXIST 问题），此点需 §5.1 修复日志后实机确认；唯一未排除的替代路径是
  `stopAllServices` 在早期被意外执行（若如此，全量日志里应有 `StopAllServices stop service`
  行，下一轮可 grep 闭环）。
- **未接触实机**：本会话未做任何设备操作；所有验证建议只涉及 recovery-ramdisk 实验镜像。
