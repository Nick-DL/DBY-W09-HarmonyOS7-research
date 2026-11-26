# task-20 / G3 静态 RE 证据索引

范围：H7（WKI-W10）图形库的内核接触面（/dev 节点、ioctl 请求号）+ DBY 4.19 内核中“参数/状态不匹配可能
BUG/panic”的路径。纯离线只读，未碰实机。

## 主文档

| 文件 | 内容 |
|---|---|
| `H7-graphics-kernel-surface.md` | H7 图形栈分层、**库→设备节点/ioctl→DBY 驱动**对照表、DBY panic 路径审计、关键反汇编片段、静态判断 |
| `panic-candidates.md` | **C1–C8 候选**（按可信度排序）、机制、一次实机验证方法、与 tracer 的对齐建议、置信度声明 |
| `candidates.json` | 候选机读版 |
| `asm/` | 关键 ioctl 调用点反汇编片段（`libmaleoon_v300.so.ioctl-sites.txt` 等） |

## 证据（evidence/，按脚本序号）

| 文件 | 内容 |
|---|---|
| `00-survey.txt` | 供体挂载/图形库清点/DBY 源码目录 |
| `01-nodes-tokens.txt` | 目标图形库的 NEEDED、`/dev` 与关键字 strings |
| `02-recon.txt` | 最新运行状态报告、preinit mknod 表、真实库路径解析（symlink→libmaleoon_v300.so） |
| `03-recon2.txt` | graphics-vdi 注入/设计、render_trace 源码、Maleoon/Vulkan ICD 字符串、H7 panic_on_oops 写入 |
| `04-recon3.txt` | 全项目 fake-node 扫描、Mesa 后端、H7 EGL 加载策略、libdrm 内容 |
| `05-ioctl-sites.json` / `05-ioctl-scan.log` | 10 个图形库的 ioctl 调用点常数（含 libdrm 87 个标准 DRM ioctl、composer VDI 60 个私有 'D' 命令） |
| `06-dby-panic-audit.txt` | DBY 4.19 驱动 BUG_ON/panic 审计、ioctl dispatch 表、KGSL/ION/dma-buf/drm 入口 |
| `07-panic-focused.txt` | sde_dbg panic 门条件、当前 test plan、ds88 preinit 的 VDI/节点注入、LD_PRELOAD tracer |
| `09-sde-panic-path.txt` | `DEFAULT_PANIC=1`、`debugfs_ctrl` 默认 0、`sde_crtc_reset_hw`/`panic("reset_hw")` 触发条件（默认不会 panic） |
| `10-final-audit.txt` | sde/*.c 无 BUG_ON、libdmabufheap 无 ion fallback、`/dev/graphics/fb0` 使用者、H7 render libs 的 DRM/EGL 引用 |
| `11-maleoon-ioctl-final.txt` | **Maleoon GPU 全部 ioctl 调用点的反汇编上下文与恢复出的私有命令号**；libdrm 消费者与节点引用 |

## 复跑

```bash
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/static-re/scripts
bash 00_survey.sh && bash 01_nodes_tokens.sh && bash 02_recon.sh && bash 03_recon2.sh \
  && bash 04_recon3.sh && python3 05_ioctl_scan.py <libs...> && bash 06_dby_audit.sh \
  && bash 07_panic_focus.sh && bash 09_sde_panic_path.sh && bash 10_final_audit.sh \
  && bash 11_final_extract.sh
```
（08 为 GPU ioctl 直接扫描的草稿脚本，结论已并入 05/11。）

## 两个关键结论（短版）

1. **纠正假设**：H7 图形 vendor 后端是 **Maleoon `libmaleoon_v300.so`（SONAME=libhvgr.so）→ `/dev/hvgr0`**，
   不是 `/dev/mali0`；`/dev/mali*` 只出现在性能/内存插件里。H7 图形库**不引用** `/dev/kgsl-3d0`、`/dev/ion`。
2. **当前镜像没有伪造 hvgr/scene/perf 节点**（只 mknod card0/ion），所以 GPU 路径只会干净失败；
   最值得优先排除的是 **原厂 Kirin composer VDI 操作 DBY 真实存在的 `/dev/graphics/fb0`**（C2）
   与 **render 进程内 HDF passthrough → 我们 DBY VDI 的 DRM buffer 生命周期**（C3）。
   GPU 私有 ioctl（`0x40045402/0xc01ccc01/0x40505007/0x40087819/0x80044601`）在伪造节点时是高风险项（C1，防守项）。
