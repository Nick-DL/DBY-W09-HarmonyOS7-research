# 项目总览与验收

## 研究对象

目标机：华为 MatePad 11 DBY-W09，Snapdragon 865 / Adreno 650。既有解锁 BL 与 root，研究基线为 HarmonyOS 4.3 自定义包、Android 12 和原厂 4.19.157 系内核。供体优先固定平板 WKI-W10 `207.0.0.109(SP6)`；WKI-W00 是曾发现的另一平板包。手机移植经验可借鉴，其资源、产品配置、窗口与系统页依赖不能直接视为平板等价。

本仓库沿用项目对供体的 H7 标记和版本记录，并不以社区 OpenHarmony 替代商业供体。OpenHarmony 的公开源代码只用于接口与行为参照。

## 已选路线

“选项 1 补齐最小服务链，选项 2 承担实机上屏”：先在正常 4.3 开机内隔离运行 H7 用户空间，验证真正系统页的服务和缓冲；再利用原厂 recovery 内核/preinit 环境及 DBY 双 plane DRM/KMS 后端接面板；最后验证 evdev → H7 输入 → 窗口 → 页面状态。

```mermaid
flowchart LR
  A[WKI 原版系统页] --> B[foundation / appspawn / BMS / AMS / WMS]
  B --> C[H7 RenderService / Surface]
  C --> D[原版 HDI + DBY buffer/composer VDI]
  D --> E[恢复环境中的双 plane DRM/KMS]
  E --> F[DBY 物理面板]
  G[实体手指 / evdev] --> H[H7 MMI 与窗口派发]
  H --> A
```

允许软件 VSync、CPU 合成/像素复制、降低分辨率/刷新率；Android SurfaceView 保留为显示桥备选。两者都必须承载真实 H7 内容和输入反馈，不能用自绘 Android 页代替。

## 完成条件

1. 运行真实 H7 系统组件，优先 `com.huawei.hmos.settings` 本地页，也可原生向导或桌面。
2. 其实际渲染结果在目标物理面板出现。
3. 至少一次实体手指操作经 H7 输入/窗口链改变页面。
4. 同轮保存实机画面、渲染来源、缓冲/提交及输入事件证据；设备恢复和基线核验完成。

当前四项均没有完整证据。已有三张原生画布诊断帧只证明绘制来源，窗口服务触发的两次 CLIENT_BUFFER 也尚未读回其最终像素。

## 启动链的边界

原 recovery 通道已执行自定义 initrd、只读挂载供体 EROFS、switch_root、进入原版二阶段 init。完整原生启动和系统页仍未成功。

自编译内核能通过 compilecheck，不能据此认定可刷或兼容 OEM 模块。历史 K1 启动失败，vermagic/CRC 不匹配。当前优先保留原厂内核、补具体缺失接口；新内核/完整 HDF 移植仍是更重的研究分支。

## 实机操作约束

不要硬编码宿主 PID、Binder minor、输入 event 编号；每次重新识别。历史 BinderFS 创建/拆卸曾触发 panic，现路线只复用经核实的实验节点。不要把 mount namespace 当成 PID、网络或内核状态隔离。

正常系统内调试不接管宿主显示；恢复环境实验应先核对分区镜像长度与哈希、BCB/misc 隐藏写入、超时退出和回退路径。旧报告的授权、节点、PID 和恢复条件是历史快照，不是新设备的操作许可或配置。
