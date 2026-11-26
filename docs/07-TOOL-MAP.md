# 工具与源码地图

## 推荐阅读的当前实现

| 路径 | 用途 | 关键前置/边界 |
| --- | --- | --- |
| `tools/prepare_donor.py` | 哈希校验的离线材料提取 | 只从操作者提供的目录或镜像读取，不下载 |
| `tools/build_vdi.sh` | 任意克隆目录构建当前 VDI | 默认 NO_PANEL_COMMIT；不依赖外部反汇编列表 |
| `work/graphics-vdi/prototype/src/buffer_vdi_dby.cpp` | 线性缓冲、导入、映射与同步 | 有限格式；不是通用 gralloc |
| `work/graphics-vdi/prototype/src/composer_dby.cpp` | 软件 VSync、真实层/缓冲、提交入口 | 当前三/四参数 ABI |
| `work/graphics-vdi/prototype/src/drm_backend.cpp` | DBY 双 plane DRM/KMS 后端 | 现场核验 connector/CRTC/plane/格式 |
| `work/buffer-chain-audit-20261122` | allocator/NativeWindow 生产者与消费者 | 最新报告挑选可用轮次，不按文件名字猜 |
| `work/rs-event-audit-20261122` | SA3901、真实服务查询、watchdog 调度 | 保持 wait policy 的 preload 顺序和作用范围 |
| `work/rs-frame-audit-20261122/frame_pixels_trace.cpp` | 原生对象/画布实际像素读回 | 只在核对的对象/调用点工作；地址随版本变化 |
| `work/window-service-audit-20261122/window_core_bootstrap.cpp` | 原版4606/4607注册与运行 | 内部函数 offset 仅对应已核对 fwk hash |
| `work/window-service-audit-20261122/run_window_direct_device.sh` | 无 ptrace 合成对照 | 依赖既有 lab 暂存；不直接搬到新设备执行 |
| `work/ability-service-audit-20261122/native_service_launcher.cpp` | 原版 NativeToken 生成/exec | `native_roles.inc` 要从自备 cfg 生成 |
| `work/ability-service-audit-20261122/native_token_query*.cpp` | 身份查找与权限正反例 | 已知正例失败，保留失败即为研究价值 |
| `tools/provision_native_roles.py` | 从供体 cfg 重新生成角色参数 | 不包含原版 cfg 或 Token DB |

## 历史与辅助目录

- `work/boot-image`：启动镜像解析/打包、shim/preinit、C 系列与 DS 系列迭代。部分旧候选含 misc/BCB 写入，必须审查。
- `work/flash-session`：恢复、分区核验和历史实验调度；不含设备基线镜像，不能直接使用原基线 hash 执行。
- `work/h7lab`、`b0-runner`、`harness-v2`：早期实验室、隔离和取证方法；旧 patch/test 序列作为历史保留。
- `work/kernel-h7-port`、`kernel-patches`、`kernel-gap`：补丁和研究脚本；未打包整个内核源码或工具链。
- `work/input-bringup`：evdev、SA3101、配置/接口预研；没有完整触摸闭环。
- `work/oobe-ui`：自绘原型历史，不能作为真实 H7 UI 证据。
- `work/dt-analysis`、`mini-init-design`、`userspace-audit`：设备树/最小服务/运行库的方法，提取文件本体不公开。
- `work/*.py|*.sh|*.c|*.cpp|*.ps1`：供体解析、smoke、追踪、shim 与早期 staging。部分是特定轮次脚本，路径/offset/身份值不具有通用性。

## 没有打包的依赖

提取的 composer-probe-root/loader-test-root、Mesa 五库、原版插件/配置、修改后的 ELF、ADB 临时目录、系统资源和所有固件需本地重建。依赖上游使用 [参考项目](09-REFERENCES.md)，不要把代码镜像当作本仓库自有源码。许可状态见 [NOTICE](../NOTICE.md)。

自绘诊断页的 font8x16.h 位图表也未分发；如需构建该历史原型，可用 tools/generate_font8x16.py 从自己持有许可的字体生成，另装 Pillow。它不属于 H7 系统页路线。
