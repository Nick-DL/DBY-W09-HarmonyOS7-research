# h7lab — Android 侧 H7 实时调试实验室（P1）

在 Android 内（root/magisk shell）用私有 mount/pid namespace 搭出一个 H7 用户态运行环境，
**不重启、不刷机**，adb 一条命令即可运行 H7 服务、看输出、抓日志。
把原来「改镜像 → 刷 recovery → 等复位回 Android → 拉日志」的 4–7 分钟循环，降到 **秒级**。

## 1. 组件

| 文件 | 作用 |
|---|---|
| `work/h7lab/h7lab.c` | 静态 aarch64 启动器/管理工具（freestanding，~41KB） |
| `work/h7lab/build.sh` | 交叉编译（clang -target aarch64-linux-gnu -nostdlib -static） |
| `work/h7lab/run-lab.ps1` | PC 侧封装：push/up/down/exec/spawn/tail/ps/script… |
| `work/h7lab/lab-upper.tar` | 预置 overlay upper（platformsdk 46 个真实 .so，绕开 erofs symlink 复位 bug） |
| `work/h7lab/build_upper.sh` | 重新生成上面的 tar（从 /var/tmp/w10sys 提取） |

## 2. 环境布局

```
/data/h7-lab/
  usr/            H7 根（overlay：lower=system.img erofs，upper=tmpfs）
  upper-seed/     platformsdk 真实文件种子（每次 up 复制进 tmpfs upper）
  logs/           持久日志 + lab boot log（H7 内也可在 /log/lab 访问）
  run/            supervisor.pid、spawn 的 <name>.pid
  status          ready / failed / starting
  loops           up 时占用的 loop 索引（down 用来自动解绑）
  devmode          safe | real —— /dev/dri/card0 用 1,3 假节点(默认) 还是真实 226,0
  ovl/            overlay 的 tmpfs upper/work
  sysro/          system.img 只读 erofs 挂载点
```

挂载清单（up 时在私有 namespace 内建立，退出即消失，不污染 Android）：
- `system.img` erofs → `/data/h7-lab/sysro`（只读）
- overlay → `usr`
- `vendor/chip_prod/sys_prod/cust` erofs → `usr/vendor` 等（只读）
- proc/sysfs → `usr/proc`、`usr/sys`（sysfs 尝试只读）
- tmpfs → `usr/dev`、`usr/tmp`、`usr/cache`、`usr/log`
- **私有 binderfs** → `usr/dev/binderfs`，`binder/hwbinder/vndbinder` 用 symlink 指进去（绝不碰 Android 自己的 /dev/binder）
- `data.img`(f2fs) → `usr/data`（H7 独立 userdata；失败则退回 bind `/data/h7-lab/shared`）
- `metadata.img`(ext4) → `usr/metadata`
- `/data/h7-lab/logs` bind → `usr/log/lab`（设备内部也能读日志）
- 设备节点：urandom/random/null/zero/full/tty/ptmx/console/kmsg(null)、dri/card0(safe 时是 null)、
  以及 Kirin 假节点（oeminfo/nvme/hicrypto/…）指向 null，避免服务等待/崩溃

## 3. 快速开始

```powershell
$lab = "D:\MatePad11\HarmonyOS7-DBY-W09\work\h7lab\run-lab.ps1"
& $lab -Action push          # 首次：部署 h7lab + upper tar（只需一次）
& $lab -Action up            # 建 lab（约 2–4 秒），打印 status + boot log
& $lab -Action status
& $lab -Action exec -Cmd "/system/bin/sh -c 'id; ls / | head; echo H7-OK'"
& $lab -Action spawn -Name samgr -Cmd "/system/bin/samgr"
Start-Sleep 2
& $lab -Action ps
& $lab -Action tail -Name samgr -Lines 100
& $lab -Action stop -Name samgr
& $lab -Action down
```

带参数的 H7 服务（例如 HDF devhost）：

```powershell
& $lab -Action spawn -Name composer -Cmd "/vendor/bin/hdf_devhost -i 12 -n composer_host -p -8 -s 2"
& $lab -Action spawn -Name render -Cmd "/system/bin/render_service"
& $lab -Action ps
& $lab -Action tail -Name render -Lines 200
```

在 lab 里跑本地脚本（推荐做测试序列）：

```powershell
# 把 PC 上的 test.sh 推到 /data/h7-lab/logs/test.sh，然后在 H7 根里执行 /log/lab/test.sh
& $lab -Action runscript -Script "D:\...\test.sh"
```

一次性/交互式命令：

```powershell
& $lab -Action exec -Cmd "/system/bin/hilug -x"   # 示例：H7 自带工具
& $lab -Action exec -Cmd "/system/bin/sh"         # 交互式（adb 有 tty 时）
```

## 4. 设计要点 / 安全规则

1. **私有 mount namespace + 传播 private**：所有挂载只存在于 lab，`down` 后自动消失；
2. **私有 binderfs**：H7 samgr 等只会成为 lab binder 的 context manager，不会影响 Android；
   严禁把 Android 的 `/dev/binder` 挂进 lab；
3. **绝不做按名杀进程**：Android 自身也有 `/system/bin/samgr`；本工具只按记录的 pid / 扫描
   `/proc/<pid>/root == /data/h7-lab/usr` 来识别 lab 进程；
4. **DRM 默认安全**：`devmode safe`（默认）把 `/dev/dri/card0` 指向 null，避免 H7 显示服务
   抢 Android 的 DRM master；确需测试显示时 `-Action devmode -Value real` 后 `down`/`up`；
5. 只写 `/data/h7-lab` 下的文件；不写 boot/ramdisk/dtbo/super/userdata 等分区，不刷镜像；
6. 每次会话结束 `-Action down`；异常时可 `-Action clean`（down + 删目录，再 `push/up` 恢复）。

## 5. 常用调试流程

```powershell
# 服务链：samgr -> hdf/composer/allocator -> render
& $lab -Action killall
& $lab -Action spawn -Name samgr -Cmd "/system/bin/samgr"
Start-Sleep 1
& $lab -Action spawn -Name hdf -Cmd "/system/bin/hdf_devmgr"
& $lab -Action spawn -Name composer -Cmd "/vendor/bin/hdf_devhost -i 12 -n composer_host -p -8 -s 2"
Start-Sleep 1
& $lab -Action spawn -Name render -Cmd "/system/bin/render_service"
Start-Sleep 3
& $lab -Action ps
& $lab -Action tail -Name render -Lines 120
```

## 6. 已知问题 / 下一步

### 6.1 新增能力（P1.1）

| 命令 | 说明 |
|---|---|
| `h7lab trace <cmd>` | ptrace 逐 syscall 追踪 lab 内程序；SIGBUS/SIGSEGV 时打印 `si_addr` 与对应 `/proc/pid/maps` 行（定位坏映射神器） |
| `h7lab init` | 在 lab 内新建 pid namespace，以 **PID1** 启动 H7 `/bin/init --second-stage`；`/dev/kmsg` 换成 FIFO，init 日志实时落盘 `/data/h7-lab/logs/h7-kmsg.log` |
| `h7lab size <path>` | 进入 lab 命名空间 stat 文件（验证 seed/stub 是否生效） |

```powershell
& $lab -Action exec -Cmd "/system/bin/sh -c ..."   # 常规执行
# trace（输出量大，建议在设备侧重定向到文件再拉取）
adb -s <serial> shell "su --no-pty -c 'timeout 20 /data/local/tmp/h7lab trace /system/bin/samgr > /data/local/tmp/tr.log 2>/dev/null'"
# 启动 H7 init（PID1 in lab pid ns）
& $lab -Action exec -Cmd ""   # 或直接：
adb -s <serial> shell "su --no-pty -c '/data/local/tmp/h7lab init; sleep 5; tail -40 /data/h7-lab/logs/h7-kmsg.log'"
```

### 6.2 P1.1 实测结论

- **H7 init 已在 lab 内启动并跑完大段初始化**（init autorun、param service、group cfg、`boot stage: init finish`），日志见 `/data/h7-lab/logs/h7-kmsg.log`；
- 卡点：init 的 `LoadSelinuxPolicy` 在 Android 已加载策略的内核上必然失败 → init 退出。假 selinuxfs（tmpfs）会被 libselinux 的 statfs 判定为非 selinuxfs，因此无效；下一步计划 **二进制 patch overlay 里的 H7 init**（把 load_policy 失败分支改为成功），或绕过该判断；
- samgr 在 lab 里的退出原因已用 `trace` 定位：SIGBUS（param 文件 mmap 尺寸不足，已用 ftruncate 稀疏 3MiB 修复）→ 之后在等待 init 的 param service（`/dev/__parameters__/...`），证明服务依赖 init 环境，运行链本身没问题；
- 若 init 再触发 Android 重启（历史发生过一次），用 `h7lab init` 前先 `dmesg -c`，重启后拉 `/data/h7-lab/logs/h7-kmsg.log` 定位最后一行。

### 6.3 平台使用注意（本轮踩坑）

- **push 后必须 `chmod 755 /data/local/tmp/h7lab`**（adb push 会重置权限，否则 `Permission denied`）；
- FIFO reader / daemon 子进程要重定向 stdio 到 `/dev/null`，否则 adb shell 会一直挂起等 EOF；
- overlay upper 必须在 **tmpfs** 上（放 /data/f2fs 会触发 Huawei 内核 `ovl_copyattr` 告警并可能重启 Android）；
- platformsdk 的 46 个 symlink 目标必须由 **PC 侧预生成**（lab-upper.tar）再 seed，绝不能在设备端从 erofs 读那些目标（会触发 erofs symlink 复位）；
- DRM 默认 safe：`/dev/dri/card0` 指向 null，避免 H7 显示服务抢 Android DRM master；需要显示实验时 `-Action devmode -Value real` 后 down/up。

### 6.5 ROUND39 更新（2026-11-14 晚）

- **seed 确定性化**：PC 侧 `build_upper4.sh` 生成 `lab-upper.tar` 时同时写入根目录 `MANIFEST`
  （52 个文件相对路径）；`h7lab` 的 `setup_lab` 改为按 MANIFEST 逐文件复制，
  日志里会出现 `seeded files (manifest)=52`。不要再用旧的递归复制逻辑。
- **fake `/proc/sysrq-trigger`**：`h7lab init` 会把该路径 bind 到 `/data/h7-lab/logs/null`；
  H7 init 的 bootfail 处理器写 `c` 触发内核 crash 时，字符只落进普通文件（可用 `od -c` 查看），
  **Android 内核不再 panic**。这是 recovery 线 AP_S_PANIC 的一类根因。
- **H7 init 当前状态**：能跑到 `boot stage: init finish` + `main, load_policy success.`，
  PID1 持续存活；但 bootfail 仍判定失败（写 sysrq c），init 之后挂起（2 个 zombie 子进程），
  尚未拉起 samgr/hdf。下一步：让 bootfail 判成功（param bootevent 注入 / patch bootfail lib / 改 cmdline）。
- 已知小 bug：`/data/h7-lab/run/init.pid` 记录的是中间父进程而非 PID1（下轮修复）。
- bbox 取证：`/data/log/bbox/<time>/last_kmsg` 是每次 panic 前的完整内核日志，排查必用；
  样例分析见 `outputs/lab-p1/bbox/` 与 `outputs/reports/H7-ROUND38/39`。

### 6.4 下一轮计划（P1.2）

1. 二进制 patch H7 init（overlay upper 替换 `/system/bin/init`）：让 `loadSelinuxPolicy` 返回成功，观察 init 继续启动哪些服务；
2. init 跑通后，用 `h7lab ps` + `tail` 逐个观察 samgr/hilogd/hdf，把 recovery 线没跑通的服务链在 lab 里跑起来；
3. 再继续 render/composer 链调试，并把结论回灌到 recovery 候选镜像。
