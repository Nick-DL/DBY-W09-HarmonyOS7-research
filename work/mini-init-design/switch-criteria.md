# 备用路线 vs 主线：对比、切换判据与工作量估计

配套 `design.md`（方案）、`service-start-list.md`（执行清单）。
本文只做离线分析与建议，不涉及任何实机操作。

---

## 0. 一句话结论

- **主线修 H7 init 仍是第一优先级**：当前卡点（`SERVICE_ATTR_INVALID`）已被并行 task-8
  缩小到"parse 阶段写 attribute 的具体代码点"，属于**可能一两次实机就通过**的类型；
  修通后 283 个 cfg 的服务/job/依赖链全部免费可用。
- **备用路线不要一步做到"全自研 PID1"**：先用 **B0 伴跑 runner**（4–7 人天）绕过
  服务管理器，用它独立验证 samgr→…→appspawn 链条；只有 B0 被 init 副作用卡死，
  才升级到 **B1a**（自研 PID1 + 命名空间内复用 H7 init 的 param 服务，10–15 人天）。
  **B1b（全自研 param）18–28 人天且 ABI 风险高，不作为默认选项。**
- **切换判据建议值：N = 8 次实机测试**（约 2 个工作日，含分析时间）——主线在
  "ServiceStart 被标 invalid / 服务无法 fork" 这一个门槛上再投入 8 次仍不能让
  `samgr` 常驻，就切 B0。若中途确认根因必须"改 H7 init 二进制（预链接/属性位/
  沙箱校验）且 2 天内无法离线落地"，则**提前切换，不必等满 8 次**。
- **两条 init 路线都不解决"桌面"**：H7 composer HDI 是 Kirin 显示 VDI，render_service
  依赖 `/dev/mali0`（DBY 是 Adreno），launcher 上屏另有 15–40 人天的图形栈工作流。
  init 路线的验收点应定义为 **M5（核心服务常驻 + SceneBoard 进程出现）**，不是"看到桌面"。

---

## 1. 现状基线（本文件写作时间点）

| 项 | 状态 | 证据 |
|---|---|---|
| 主线阶段 | H7 init 以 PID1 稳定运行 322s；param 服务/socket/触发器可用；所有 `start <svc>` 被 `SERVICE_ATTR_INVALID` 拒绝 | `outputs/reports/H7-ROUND23..29*.md` |
| 卡点定位进展 | 并行 task-8 已定位 INVALID 位在 parse 阶段被写（`InitAddServiceParseHook` 附近 0x62850/0x62b70），并排查 sandbox/prelink 分支 | `work/lead-analysis/init-service-rootcause/`（写作时进行中） |
| 设备测试通道 | recovery_ramdisk 替换（零风险通道），约 5.5 分钟/次刷写 + 观测；task-11 在做单镜像多点探测 | `outputs/flash-readiness/flash-and-recovery-analysis.md`、`work/harness-v2/`（进行中） |
| 用户预算 | 明确要求减少重启/磨损；总测试次数应克制使用 | 任务说明与 AGENT_HANDOFF |
| 备用路线 | 本任务完成设计；**未写任何实现代码、未碰实机** | 本目录 |

---

## 2. 三条路线对比

评分：★=低/好，★★★=高/差。工作量单位：人天（1 人全职、含调试余量）。

| 维度 | 主线 M：修 H7 init | B0：伴跑 runner | B1a：自研 PID1 + ns 内 H7 init | B1b：全自研 PID1 |
|---|---|---|---|---|
| 核心思路 | 修 ServiceStart invalid 根因，让 init 自己起服务 | init 只当 param/bootevent 守护，runner 按表 fork | 自研 PID1 + H7 init 在 PID/mount ns 内当参数守护 | 自研 PID1 + 自实现 param 服务 |
| 绕开 invalid | 否（要修） | **是** | 是 | 是 |
| param 服务 | 复用（原生） | 复用（原生） | 复用（ns 内，ABI 原生） | **自实现（ABI 风险）** |
| bootevent/job 语义 | 全量免费 | 复用 H7 插件，缺失事件补写 | 复用 | 自实现 |
| PID1 控制权 | H7 init | H7 init（已 drop CAP_SYS_BOOT、有 LD_PRELOAD 兜底） | 我们 | 我们 |
| 到 M5 工作量 | **0–3**（根因若简单） | **4–7** | 10–15 | 18–28 |
| 到 M5 测试次数 | 0–5（取决于根因） | 6–10 | 10–15 | 15–25 |
| 成功率（主观） | 中高（根因已缩小范围） | **高**（依赖面最小） | 中（namespace 调试） | 低-中（ABI/版本匹配） |
| 失败杀伤 | 不失败则已；失败时仍需 B0 | 低：失败也只浪费 4–7 人天 | 中 | 高：param ABI 不对可能全部作废 |
| 对主线的反哺 | — | **强**：runner 成功即证明服务本身可用，主线只需修 init 差异 | 中 | 弱 |
| 是否解决图形瓶颈 | 否 | 否 | 否 | 否 |

**结论**：B0 的性价比远高于 B1；B1 中优先 B1a。B1b 只在"必须完全自研 PID1 且不能依赖
H7 init 任何部分"的极端假设下才考虑。

---

## 3. 切换判据（建议值）

### 3.1 主 → 备用（切 B0）的触发条件（满足任一即触发）

| # | 条件 | 建议阈值 | 说明 |
|---|---|---|---|
| T1 | 主线在 ServiceStart invalid 门槛上消耗的实机测试次数 | **≥ 8 次**（从本文件写作时的下一次测试起算） | 8 次 ≈ 2 个工作日（按 ~6 分钟/次刷写+观测 + 同等分析时间）；8 次足够覆盖"cfg schema / sandbox / prelink / path stat"四类假设各两轮 |
| T2 | 根因确认"必须 patch H7 init 二进制"（预链接表、属性位硬编码、Huawei 私有校验），且 2 天内无法离线产出可复现补丁 | 确认即触发 | 改二进制不可维护，且每次 H7 更新都会失效；B0 不依赖它 |
| T3 | 主线出现新的同类阻塞（修好 invalid 后又冒出第二个"必须改 H7 二进制"的门槛） | 出现即触发 | 说明 H7 init 与 DBY 的差异是系统性的，逐点修不划算 |
| T4 | 主线造成不可解释的设备复位/panic ≥ 2 次且无法定位到我们的 preinit/stub | 2 次即触发 | 安全第一；B0 对 init 副作用面更小（不经过服务管理器/插件链） |
| T5 | 时间预算告急（用户给出的总测试预算剩余 < 10 次）且主线 M1（samgr 常驻）尚未达成 | 触发 | B0 用 1–2 次测试即可换到 M1 里程碑，先锁定可行性 |

**推荐阈值 N=8 的理由**：
1. 主线当前离根因很近（task-8 已把范围缩到 parse 阶段 2 个写入点），大概率 <8 次内出结论；
2. 8 次 ≈ 2 天，是"不伤士气、不误工期"的上限；
3. 用户总预算有限（约 30 次量级），8 次（约 27%）给主线已经足够，剩下留给 B0/图形；
4. B0 的 6–10 次测试可以与主线共享（同一个 harness、同一批镜像时间），
   即使主线 8 次内修通，B0 的服务表/启动原语也能立刻用于验证主线修得对不对。

### 3.2 B0 → B1a 的升级触发条件（满足任一）

| # | 条件 | 说明 |
|---|---|---|
| U1 | B0 下 samgr/hdf_devmgr/foundation 有 ≥2 个服务稳定失败，且失败原因指向"init 提供的非 param 功能"（fd_holder 鉴权、init_control_fd、sandbox namespace、init 的 job 副作用无法屏蔽） | 这些正是 B1a 自己当 PID1 才能掌控的 |
| U2 | 屏蔽 H7 init 服务 cfg 后，init 仍会做危险副作用（自动 reboot、watchdog、critical 处理）且无法用 stub/preload 抑制 | 需要在 PID1 层拦 |
| U3 | 需要精确控制启动顺序/重启策略/降级策略（例如某服务必须在 X 之前，而 init 的 job 链不可裁剪） | B0 下 init 的 pre-init/init job 固定，B1 可控 |
| U4 | B0 已达成 M5，接下来要长期稳定运行 + 需要 PID1 级故障处理（看门狗、双系统回退） | 属于产品化需求，可后置 |

### 3.3 停止备用线、回归主线的条件

- 主线达成 M1（samgr 常驻）→ **B0 暂停实现，但保留设计**；主线继续。
- 主线达成 M5（核心服务常驻 + bootevent 链）→ 备用线关闭；`work/mini-init-design/`
  归档为技术储备。
- 任何时刻用户要求停止/收敛测试 → 只做离线部分。

### 3.4 决策树

```
主线当前卡点 = ServiceStart invalid
│
├─ 根因已定位且修复方案“只改 cfg/环境文件”（<1 天可落地）
│   └─ 继续主线（不要再投入备用线）                       ← 第一优先级
│
├─ 根因需 patch H7 init 二进制 / 2 天内无法落地（T2）
│   └─ 立即切 B0（写 runner + ueventd/samgr 两个服务，1–2 次实机验 M1）
│
└─ 再投入 ≥8 次实机仍无 M1（T1）
    └─ 切 B0
         │
         ├─ B0 在 6–10 次测试内达成 M5（或至少 M4）
         │   └─ 继续 B0 → 与图形栈工作流合流 → 目标 M6/M7
         │
         └─ B0 出现 U1/U2/U3
             └─ 升级 B1a（自研 PID1 + ns 内 H7 init，10–15 人天）
                  │
                  └─ B1a 仍失败（param/namespace 不可解）
                      └─ B1b（全自研 param，18–28 人天，高风险，最后手段）
```

---

## 4. 工作量估计明细

### 4.1 B0（伴跑 runner）

| 工作项 | 人天 |
|---|---|
| 服务表生成 + `services_min.h`（15 服务的 path/argv/uid/gid/caps/socket/env） | 0.5 |
| runner 骨架（freestanding：clone/exec/chroot/wait/日志；复用 preinit syscall wrapper） | 0.5 |
| socket 预创建 + `OHOS_SOCKET_*` env + fd 继承 | 0.5 |
| uid/gid/caps/setsid/stdio 重定向（含实测校准） | 0.5 |
| 目录/命令表（从供体 job 抽取 mkdir/chown/chmod/write） | 0.5 |
| param 最小 client（或先用 `/system/bin/param` 轮询 + 之后原生实现） | 0.5–1 |
| P0/P1（ueventd+samgr）调试 + 实机验证 | 1 |
| P2–P5（hdf/render/foundation/appspawn）逐个推进 + 失败分类 | 1.5–2 |
| bootevent 兜底 + 状态 param 回写 + restart 状态机 | 0.5 |
| 调试余量（2–3 次失败重跑 + 分析） | 1–1.5 |
| **合计** | **6–8（保守 4–7 可到 M1–M4；到 M5 取上限）** |
| 测试次数 | M1：1–2；M4：3–5；M5：6–10 |

### 4.2 B1a（自研 PID1 + 命名空间 H7 init）

| 工作项 | 人天 |
|---|---|
| B0 全部（跑步机可复用） | 4–7 |
| PID/mount namespace 搭建（unshare/fork/mount proc/**把 runner 与服务也放进同一 namespace**/socket 分工） | 2–3 |
| H7 init 子进程副作用抑制（CAP_SYS_BOOT drop、reboot_trap 不能覆盖静态 init → 用 cap 限制；mount ns 隔离） | 1–2 |
| bootevent/boot.completed 兜底、`ohos.ctl.*` 转发（可选） | 0.5–1 |
| 调试余量 | 1.5–2 |
| **合计** | **10–15** |
| 测试次数 | 10–15 |

> 注意：B1a 有一个容易踩的坑——H7 init 的 `MountBasicFs()` 会在 `access("/dev/null")`
> 失败时 `mount("tmpfs","/dev")`，导致 `/dev/__parameters__` 落到它的私有 mount namespace
> 里，外面服务的 param mmap 会失败。解法是在 ns 入口先 `MS_REC|MS_BIND` 递归 bind 宿主
> /dev（同一 tmpfs，binderfs 子挂载一并带过来，不要重新 mount binderfs）再 exec init，
> init 看到 /dev/null 存在就跳过挂载，workspace 即在共享 tmpfs 上（详见 `design.md` §4.6）。

### 4.3 B1b（全自研 param）

| 工作项 | 人天 |
|---|---|
| B1a 全部（除 ns 部分，可复用大部分） | 8–11 |
| param workspace 共享内存 ABI（结构/trie/大小/版本）+ `.para` 加载 | 3–5 |
| param socket 服务端（6 种消息 + 响应） | 1.5–2 |
| 触发引擎 + `param:` 条件 job + bootevent 计数 | 1.5–2 |
| `ohos.ctl.start/stop/term` + 状态 param | 0.5–1 |
| ABI 交叉验证 + 调试余量（必须实机） | 3–5 |
| **合计** | **18–28** |
| 测试次数 | 15–25 |

### 4.4 图形栈（不计入 init 路线，但决定"桌面"）

| 工作项 | 人天（粗估） | 说明 |
|---|---|---|
| composer HDI 实现（DBY msm_drm ↔ H7 display composer 接口） | 8–20 | 最大不确定项；也可考虑改写 render_service 图形后端走 Mesa/KGSL |
| render_service 的 Adreno/KGSL 适配（`/dev/mali0` 依赖） | 5–12 | 已有 Mesa KGSL 离屏验证基础（历史证据），但 RS 是私有栈 |
| 输入 HDI（触摸） | 2–4 | DBY 触摸节点与 H7 input HDI 接口 |
| 联调/上屏 | 3–6 | |
| **合计** | **18–42** | 风险独立；与 init 路线**并行**，不是串行依赖 |

---

## 5. 测试次数预算分配建议（按剩余预算 R 次）

假定"进入桌面"的用户期望仍是总目标，但 init 与图形是两个独立瓶颈。
建议按"先锁定 init 可行性，再赌图形"分配：

| 用途 | 次数 | 触发/说明 |
|---|---|---|
| 主线修 invalid（含回归验证） | 8 | 到 T1 阈值仍未成 → 停 |
| B0 到 M1（samgr 常驻） | 2 | 1 次成功即省下 1 次 |
| B0 到 M4（foundation BMS ready） | 4 | 可与主线共享 harness/镜像时间 |
| B0 到 M5（appspawn+SceneBoard 进程） | 3 | 图形栈未就绪时可能卡在 render |
| 图形栈验证（composer/RS/输入/上屏） | 剩余预算 − 17 | 若剩余不足，优先"进程/窗口存在"而非"像素上屏" |
| 缓冲（失败重跑/回归） | ≥3 | 必留 |

若 R（剩余总预算）< 20：建议只承诺 **M1（samgr 常驻）** 这一确定可达的里程碑，
把"桌面"作为下一阶段目标，避免预算耗尽在不确定的图形栈上。

---

## 6. 风险与取舍（决策者需要知道的）

1. **备用路线救不了图形瓶颈**。如果最终目标是"HMOS7 桌面"，即使 init 路线完美，
   composer HDI + render_service GPU 后端仍是硬骨头；两条 init 路线都要与图形栈并行推进。
2. **B0 的"成功"可能比主线"成功"更早到达**：B0 的 M1（samgr 常驻）只需 1–2 次测试，
   而主线在 invalid 根因上可能还要 3–5 次。建议 B0 的 M1 作为"低成本保险"先买。
3. **主线仍有最高优先级**：主线一旦修通，服务/依赖/job 全量免费；B0 的覆盖面只有我们
   手工挑选的 15 个服务。不要在主线明确可修时过度投入备用线。
4. **B1b 的 ABI 风险可能让投入作废**：param workspace 结构必须与 H7 版 libsystemparam
   匹配，OH 参考源码版本（970d25f5，OH 4.1 期）与 H7（HarmonyOS 7 / OH 5.x 期）大概率
   不同代，直接编译 OH param 服务很可能不兼容。**若必须走 B1b，先花 0.5–1 天做 ABI 探针。**
5. **测试磨损与恢复**：所有验证继续只走 recovery_ramdisk 通道（零风险），
   不写 boot/dtbo/super/userdata；B0/B1 的镜像制作复用现有 `build_h7_dsNN.sh` 流程。

---

## 7. 建议 Lead 现在就做的三件事

1. **把 N=8 写进主线计划**：给 task-8 一个明确的"8 次测试/2 天"时间盒；
   超过则立即把 B0 提升为并行工作项（不需要等 B0 设计评审）。
2. **让 B0 的 M1（samgr 单服务）先跑一次**：这是整个备用路线里性价比最高的一步，
   1–2 人天 + 1–2 次测试即可证明"绕过 H7 init 服务管理器"成立。
3. **把图形栈拆成独立工作流并尽早启动**：composer HDI/RS 后端是桌面目标的真正长杆，
   init 路线是否切换都不改变它的优先级。
