# work/mini-init-design — 备用路线（自研最小 init）设计包

任务：shared task-12（P2 备用路线）。状态：**离线设计完成**，未写 boot-image 源码、未碰实机、未刷写。
作者：mini-init-architect；日期：2026-11-08。

## 一句话结论

**先用 B0（H7 init 继续当 PID1、只留 param/bootevent 守护；preinit 另起一个静态 runner
按表 fork 服务，屏蔽服务 cfg），4–7 人天可验证到 samgr→foundation→appspawn 链条；
全自研 PID1（B1b）主要卡在 param 共享内存工作区 ABI，18–28 人天且风险高，不建议作为默认。
切换判据建议：主线在 ServiceStart invalid 门槛上再投入 8 次实机测试仍不能让 samgr 常驻 →
切 B0；若确认必须改 H7 init 二进制且 2 天内不可落地 → 提前切。
两条 init 路线都不解决"桌面"：H7 composer HDI/`/dev/mali0` 与 DBY msm_drm/Adreno 不匹配，
launcher 上屏另有 15–40 人天图形栈工作流，init 路线验收点应定为 M5（核心服务常驻+SceneBoard 进程）。**

## 文件索引

| 文件 | 内容 |
|---|---|
| `design.md` | 主设计：三路线（M/B0/B1a/B1b）对比、B0 形态、B1 自研 PID1 详细设计（S0–S8 阶段、挂载表、fork/exec 原语、socket/env 传递、服务表生成、启动顺序、19 个 bootevent 闭合策略、init 功能复刻矩阵与人天、风险登记、下一步动作） |
| `service-start-list.md` | 最小服务启动清单（ueventd→samgr→hdf_devmgr/composer_host→render_service→foundation→appspawn，及可选的 input/支撑服务），每个服务的 cfg/path/argv/uid/gid/caps/socket/env/bootevent/观测证据/失败分类；伪代码；离线预检清单；实机证据包格式 |
| `switch-criteria.md` | 与主线对比表、切换判据 T1–T5（建议 N=8 次测试）、升级判据 U1–U4、决策树、人天明细（B0 4–7、B1a 10–15、B1b 18–28、图形 18–42）、测试预算分配建议、风险与取舍 |
| `data/h7-service-tables.json` | 从供体 `/var/tmp/w10*` 的 283 个 cfg 离线生成的 343 服务/350 定义全量表：最小链 15 项、11 个 boot 服务、62 个 condition 服务、19 个 bootevent、全部 job 命令统计与 start/exec job 清单 |
| `data/offline-verify.txt` | 离线预检结果：最小链 15/15 可执行文件存在、NEEDED 共享库全部可解析、uid/gid 可解析、19 bootevent 齐全（errors=0 warnings=0） |
| `data/minimal-specs-dump.txt` | 最小链每个服务的完整字段 dump（人读版） |
| `scripts/gen_service_table.py` | 服务表生成器（B0/B1 编译期常量表的数据来源；只读供体） |
| `scripts/verify_offline.py` | 离线预检脚本（在 WSL 中运行；只读供体树，校验最小链可执行/依赖/uid/bootevent） |
| `scripts/dump_minimal_specs.py`、`dump_bootevents.py` | 派生视图脚本 |
| `scripts/survey_donor*.sh` + `donor-survey*.txt` | 供体只读扫描：cfg/socket/服务/uid/设备节点/驱动依赖/图形栈/init 插件等证据 |
| `scripts/param-ipc-survey.txt` | param IPC 机制证据（`/dev/__parameters__` 是目录+文件 mmap 而非内核设备；客户端走 paramservice socket） |
| `scripts/toolchain-check.txt` | 交叉编译环境现状（clang 21+lld 可用 freestanding；无 aarch64 glibc/musl sysroot、无 qemu） |
| `scripts/inventory_services.py/.out.txt` | 早期全量 cfg 解析清单 |

## 复现方式（全部只读，不改任何东西）

```powershell
# 在项目根执行（WSL 入口）
wsl -d Ubuntu -u root -- python3 /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/mini-init-design/scripts/gen_service_table.py
wsl -d Ubuntu -u root -- python3 /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/mini-init-design/scripts/verify_offline.py
wsl -d Ubuntu -u root -- bash     /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/mini-init-design/scripts/survey_donor.sh
# …其余 survey_*.sh 同理；输出落在 scripts/ 下同名 .txt
```

依赖：WSL Ubuntu + 已解包的供体树 `/var/tmp/w10sys`、`/var/tmp/w10mnt-{vendor,sys_prod,chip_prod}`；
`gen_service_table.py` 若找不到供体树会写出空表，不报错（设计文档中的数字来自本次完成的扫描）。

## 边界声明

- 本目录所有内容为**离线分析/设计**，不含 boot-image 源码改动、不含实机脚本、不含刷写步骤。
- 未经 Lead/用户授权，不执行任何实机测试或分区写入。
- 数据集（`data/h7-service-tables.json`）是供体 H7（HarmonyOS 7 / WKI-W10）的快照导出，
  后续如换供体版本需重新生成。
