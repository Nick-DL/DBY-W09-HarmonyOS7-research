# 离线验证汇总（task-16: B0 M2 多服务 runner）

日期：2026-11-08；执行者：mini-init-architect。全部为离线/WSL 操作，
未访问设备、未刷写分区、未修改 `work/boot-image/` 源码。

## 0. 结论

| 验证项 | 结果 | 证据文件 |
|---|---|---|
| runner 编译（aarch64 静态 freestanding）+ ELF/字符串检查 | **PASS**（55,616 B，无 PT_INTERP/NEEDED；7 服务路径、/dev 修复、AppSpawn/OHOS_SOC、delay/devfix 字符串齐全） | `build/b0runner-hashes.txt`、`build/b0runner.strings.txt` |
| host 逻辑自测（M1 全部 + M2 新增：delay/list-plan/only/skip/devfix） | **58/58 PASS** | `verification/selftest-output.txt` |
| 服务表一致性（8 服务逐项：argv/uid/gids/caps/socket/bootevent/rbd/预建目录；与 mini-init-design+供体 passwd/group 交叉核对） | **PASS**（fails=0） | `verification/service-table-check.txt` |
| 镜像离线校验（ANDROID! header、newc cpio、权限、嵌入哈希、双 hook 字符串、7 服务/设备字符串、plan+deadman） | **PASS**（fails=0） | `verification/image-check.txt` |
| 集成校验（表 + harness-v2 plan 校验器 + harness hook 链编译 + 镜像） | **PASS**（fails=0） | `verification/integration-check.txt` |

## 1. 产物指纹（M2）

```
镜像       : work/b0-runner/build/image-b0-m2/recovery_ramdisk-b0-b0-m2.img
            sha256 c75228492b6109b9a21686075424445f1df244f8eaad0d70e6ffd2f730ebe457
            37,748,736 bytes（stock recovery_ramdisk header 保留，ramdisk gz 69,712 B）
b0runner   : work/b0-runner/build/b0runner
            sha256 ec59cdd78ba4c0b65805afd2209be43042ba43cb8f168f3f4c5330c01ff8f0d4
            ELF 64-bit aarch64, statically linked, 55,616 bytes
base       : work/boot-image/h7/h7_preinit_v72.c 快照
            sha256 7e16ed8ce3dcc31aeb21edb3af633884070e6e1da966bbc96a55b5c37e2cbbf0
            （构建时自动快照；并 strip 掉 v70+ 的 150 行直连 samgr 探针块）
B0 patched : h7_preinit_b0-m2_b0.c    sha256 527f93647a22bbb2c286a4c92996d00a334e166a555de478b8aeaaba3d8fdc99
最终 patched: h7_preinit_b0-m2.c      sha256 22406c39db29a5787f59b6d83a09fc0a4211fb4ad99470eb27191888c14fdab8
plan       : plans/b0-m2-probe-plan.txt sha256 440ca6feef6e54b1eeb3f536a1fefe498168102429ed40d0fb344b173270dfec
manifest   : build/image-b0-m2/manifest.json
```

## 2. 复跑命令（WSL）

```bash
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
python3 $ROOT/work/b0-runner/scripts/gen_service_table.py          # 重新生成表
bash    $ROOT/work/b0-runner/tools/build_b0_runner.sh --check       # 1) 编译 + ELF 检查
bash    $ROOT/work/b0-runner/tools/selftest_host.sh                 # 2) host 自测（58 断言）
python3 $ROOT/work/b0-runner/scripts/check_service_table.py         # 3) 服务表一致性
bash    $ROOT/work/b0-runner/tools/build_b0_image.sh --tag b0-m2    # 4) 重建镜像
python3 $ROOT/work/b0-runner/tools/verify_b0_image.py               # 5) 镜像校验
bash    $ROOT/work/b0-runner/tools/verify_integration.sh            # 6) 集成校验
```

## 3. 服务表（设备镜像内实际顺序）

```
1 samgr          /system/bin/samgr                    uid 5555   gids 5555,1000,3009,1065
2 hdf_devmgr     /system/bin/hdf_devmgr               uid 3044   gids 3044,3009,3066,1065
3 composer_host  /vendor/bin/hdf_devhost -i 12 ...    uid 3036   caps SYS_NICE,DAC_OVERRIDE,DAC_READ_SEARCH
4 allocator_host /vendor/bin/hdf_devhost -i 11 ...    uid 3041   caps DAC_OVERRIDE,DAC_READ_SEARCH
5 render_service /system/bin/render_service           uid 1003   caps SYS_NICE
6 foundation     /system/bin/sa_main <profile>        uid 5523   caps SYS_PTRACE,KILL
7 appspawn       /system/bin/appspawn ...             uid 0      socket AppSpawn 0660 root:6005
（ueventd 默认 disabled，--all 可尝试）
```

预建目录（来自供体 cfg job `mkdir`）：samgr 1、render_service 19、foundation 21、appspawn 8。

## 4. host 自测覆盖的 M2 新特性（58 断言摘要）

- 单服务模式回归：argv/uid(65534)/log 覆盖、fork/exec、setsid、stdio、env、cwd；
- `--delay-ms 1200`：日志记录 + 实际耗时 ≥1.1s；
- `--list-plan`：默认 7 服务 enabled、ueventd disabled；7 个服务的 path/uid/gids/caps/预建目录/socket 字段逐项核对；
- `--only samgr` / `--skip foundation,render_service` 过滤；
- `--devfix-prefix` 假根：devfix summary、binder→binderfs/binder symlink、/dev/unix/socket 创建；
- 观测：alive/binder/children 采样、exit code/signal、daemon 生命周期、exec-fail errno=2→code 127。

## 5. 说明

- host 自测使用 libc shim 编译同一份 `b0_runner.c`（`-DB0_HOST_TEST`）；设备构建使用
  freestanding raw syscall 分支，共享全部业务逻辑（服务表遍历、delay、devfix、fork/exec、
  uid/gid/caps、socket/env、/proc 采样、退出码）。host 通过不替代实机，只用于无 aarch64
  运行环境（WSL 无 qemu-user）时的逻辑回归。
- 镜像构建/验证只写 `work/b0-runner/`；`work/boot-image` 仅被读取。
- M1（b0-m1）的验证结果保留在 git/历史文件中；本文件为 M2 最新结果。
