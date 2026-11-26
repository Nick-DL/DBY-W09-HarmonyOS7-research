# 建议补丁片段（供 Lead 在 preinit/overlay 中实现）

> 依据：`notes.md`。所有改动只涉及 recovery-ramdisk 实验镜像（不改 boot-image 源码、不碰实机）。
> 以下片段按“先日志、再环境、后绕过污染”的顺序落地。

## 1) 修复 init 日志（必须先做，才能看到首批 `pathArgs invalid`）

H7 init 的 `LogInit()` 只有在 `mknod("/dev/kmsg")` 成功时才 `OpenLogDevice()`；wrapper
预创建 `/dev/kmsg` 会让它 EEXIST 跳过，导致 INIT_LOG 丢弃（task-6 已定位）。
在 `h7_preinit_*.c` 里 exec 第二阶段 init 之前（chroot 之后也行，两种命名空间都可用 `/dev/kmsg`）：

```c
/* right before execve /bin/init --second-stage */
sys1(SYS_unlink, (i64)"/dev/kmsg");   /* keep logger's already-open read fd */
```

可选：不要再用 `mknod` 预创建 kmsg；logger 在 exec 前打开 `/dev/kmsg` 的读 fd 即可持续工作。

判据（修好后应出现）：
```
[1:init][Init][INFO][init_common_service.c:711]ServiceStart starting:samgr
[1:init][Init][ERROR][init_common_service.c:683]ServiceStart pathArgs invalid, please check samgr,/system/bin/samgr   ← 首批
... 之后手动触发才是 ...
[1:init][Init][ERROR][init_common_service.c:673]ServiceStart invalid:samgr
```

## 2) fstab / hardware 名修复（ds68 实测 hardware=qcom → 找不到 /vendor/etc/fstab.qcom）

先例日志：
```
[init_utils.c:849]GetParameterFromCmdLine: ret=0,paramName=hardware,value=qcom
[fstab.c:309]fstab file is /vendor/etc/fstab.qcom
[fstab.c:202]Open /vendor/etc/fstab.qcom failed, err = 2
[reboot_misc.c:77]Failed to get misc path
```

方案 A（最简单）：在 vendor overlay 里放一份 `/vendor/etc/fstab.qcom`，内容取 H7
`/vendor/etc/fstab.KirinT93B` 的 fstab 行（或至少 data/misc 需要的行）。
方案 B（更正确）：让 `hardware` 解析成 KirinT93B：
- preinit 在 `/proc/cmdline` 不可写的情况下，用 overlay 提供
  `/system/etc/param/ohos.para` 增补 `ohos.boot.hardware=KirinT93B`
  （注意 param 文件加载顺序/同名覆盖，`/system/etc/param` 是 H7 自己解析的）；
- 或在 preinit 里对 `/vendor/etc/fstab.qcom` 做 bind mount 指向
  `/vendor/etc/fstab.KirinT93B`（若 vendor 是只读 erofs，可用 overlay upper 放同名文件）。

同时确认 `init.cfg` 导入的 `/vendor/etc/init.${ohos.boot.hardware}.cfg` 也一样：
要么提供 `init.qcom.cfg`（内容取 `init.KirinT93B.cfg`），要么把 hardware 改对。

## 3) 恢复 `mksandbox system`（chipset 保持屏蔽）

当前 `patch_init_cfg()` 同时删掉 `mksandbox system` 和 `mksandbox chipset`；
`const.sandbox=enable`（`/system/etc/param/ohos.para`）时 system 沙箱根缺失会让
后续服务 sandbox 相关路径/属性异常（虽不直接置 INVALID，但会让 fork 后 setup 失败）。
建议：

```c
/* patch_init_cfg(): drop chipset sandbox only */
const char *needles[] = { "mksandbox chipset", "start watchdog_service" };
/* keep "mksandbox system" */
```

## 4) 绕过“启动批次污染”（服务首启前视图未就绪）

选项 A：把 `/system/etc/init/*.cfg` 中 `"start-mode" : "boot"` 改成 `"condition"`，
全部服务改为 param/手动触发（仿照现有 cfg 文本重写机制，避免 32KB 截断，见 §5）。
选项 B：用全新名字的自定义服务做首启（不需要改任何供体 cfg）：

```jsonc
// /mnt/ovl/upper/system/etc/init/zz-svc-a.cfg   ← 只含 services
{ "services" : [{
    "name" : "h7t_a",
    "path" : [ "/system/bin/param" ],
    "start-mode" : "condition"
}]}

// /mnt/ovl/upper/system/etc/init/zz-svc-b.cfg
{ "services" : [{
    "name" : "h7t_b",
    "path" : [ "/system/bin/samgr" ],
    "uid" : "samgr",
    "gid" : [ "samgr", "system", "readproc", "data_reserve" ],
    "secon" : "u:r:samgr:s0",
    "start-mode" : "condition"
}]}

// /mnt/ovl/upper/system/etc/init/zz-job.cfg     ← 只含 jobs（与 services 分文件，避免解析互拖）
{ "jobs" : [
    { "name" : "param:h7.a=*", "condition" : "h7.a=*", "cmds" : [ "start h7t_a" ] },
    { "name" : "param:h7.b=*", "condition" : "h7.b=*", "cmds" : [ "start h7t_b" ] }
]}
```

触发：`param set h7.a 1`、`param set h7.b 1`。
- h7t_a 若 `pathArgs invalid …/system/bin/param` → `/system/bin` 整体不可 stat（视图问题，修 §5/§2+§5.2）。
- h7t_a 能 fork → 路径视图 OK；再看 h7t_b：
  - h7t_b `starting` + fork → samgr 之前只是被首批污染（结论闭环）；
  - h7t_b `invalid` → 说明还有第三种置位路径，回看 StopAllServices/console 分支（grep 全量日志）。

## 5) 文本重写 cfg 时避免 32KB 截断

现有 `override_cfg_drop()`/`patch_init_cfg()` 用 `static char buf[32768]; read(...,32767)`，
而供体 `hitrace.cfg` 53254B、`init.sched.cfg` 46054B。若需重写所有 cfg：
改为循环 `read(...,8192)` 流式逐行处理（同 `copy_file()` 的分块写法），并校验输出 JSON 可解析。

## 6) 下一轮日志验查清单（grep 关键字）

```
ServiceStart starting|ServiceStart invalid|pathArgs invalid|parse config error
Failed to get (uid|gid|setuid|cgroup|sandbox|ondemand|console|caps) for service
StopAllServices stop service|stop appspawn end|stop service
IsServiceInvalid falied|Service .* start failed
boot stage|ReadConfig|parse config|InitParamService|mksandbox|mount_fstab_sp
```
若修复日志后仍看不到首批 `pathArgs invalid`，而 `grep StopAllServices` 有命中 →
根因转到 `stopAllServices`（init.reboot.cfg 的 reboot job 被提前触发，例如
bootfail/deadman/kick 逻辑），需再查 reboot job 的触发源。
