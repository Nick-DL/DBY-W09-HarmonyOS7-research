# 原版 AccessToken / NativeToken 检查点

整理日期 2026-11-26；实验发生于 2026-11-22。依据本地 `work/ability-service-audit-20261122/access-contexts-run.out`、`native-query-run.out`、`native-seed-fault.log` 及源码；原始日志/数据不随公开包分发。

## 已完成

1. 从同版 WKI 提取原版 NativeToken API、AccessToken3503及依赖，整理92个 Ability库；仍依赖窗口库及既有运行根。
2. 按原 init 的 `d-caps`、权限、ACL、APL字段生成6个角色参数；没有手写 Token ID。开发 UID=0 明确匹配实际执行身份，不代表恢复了供体 UID/SELinux 域。
3. 首次 GetAccessTokenId 在 Restorecon/selabel 缺少 file_contexts 的清理路径崩溃；仅跟踪新 fork 的实验进程捕获。补入 system/vendor 原版 file_contexts 后，六角色生成成功，原 API 写出7114字节 nativetoken.json。
4. 设置 AccessToken 服务身份后，内核 GET readback 与生成值相同，exec 后构造器再次读取相同值。
5. 原版 SA3503 通过真实 CheckSystemAbility 查询得到非空对象，不存在 SA999999 返回空，5s观察仍存活。
6. 原版 AccessTokenKit::GetNativeTokenId 返回六角色中被查询角色的对应非零 ID，类型为 Native；不存在进程返回0。

## 仍然失败

通过原版 SDK 查询四项原 cfg 中声明的权限（AccessToken/foundation/render_service）全部返回 -1；appspawn未声明权限的负例也返回-1。**身份映射成功不能等同于权限授予正确。**

随后准备了显式 crossIpc 对照与最小 foundation profile；其 runner 会在权限查询失败时退出，尚没有成功启动 foundation/BMS/AMS/Settings 的归档证据。不要把“已准备 bootstrap/profile/闭包”说成“应用服务已运行”。

## 下一步假设

原版 `libaccesstoken_json_parse.z.so` 引用 `/etc/access_token/accesstoken_config.json`、`accesstoken_permission_features.json` 与定义扩展；现 runner 的配置绑定偏向 `/system/etc/access_token`。先确认真实根目录是否使两者可见，再检查权限定义/特性与入库、原版 SDK 默认/显式 IPC 的差别。缺少路径是待验证假设，尚未证明为根因。

原厂内核缺部分权限表 ioctl 的历史证据仍有效，但不能在缺少正确服务配置的情况下据此认定本轮拒绝全由内核造成。

本阶段未重启、未刷写或接管面板，仍未有真实系统 UI/实体触摸。
