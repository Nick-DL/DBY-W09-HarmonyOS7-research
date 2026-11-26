# 备选：USB HID 鼠标/键盘支持（OOBE 输入解析改动建议）

前提：T1（mknod `/dev/input/event*`）若因 recovery 下 THP 不出事件而失败，用 OTG USB 鼠标作为交互兜底。
内核配置已确认：`CONFIG_HID=y`、`HID_GENERIC=y`、`USB_HID=y`、`USB_HIDDEV=y`、`INPUT_EVDEV=y`；
`INPUT_MOUSEDEV=n`（没有 `/dev/input/mice`，必须读 evdev）。
USB 角色：`USB_DWC3_DUAL_ROLE=y`、`TYPEC=y`（但 `TYPEC_TCPM`/`TYPEC_UCSI`=n）、`EXTCON_USB_GPIO=y` ——
OTG host 模式是否在 recovery 自动生效需实测（插鼠标后看 recovery kmsg 是否出现 `usb 1-1: new ... device`
与 `hid-generic`，以及 `/sys/class/input/eventN/device/name` 是否出现 `USB Optical Mouse`）。

## 1. OOBE 现有输入路径（oobe_ui.h）

- `oobe_probe_event(idx, dev)`：打开 `/dev/input/event{idx}`，用 `EVIOCGBIT(0)` 检查 `EV_ABS`，
  再检查 ABS_MT 相关位、用 `EVIOCGABS` 读 X/Y 范围 → 只接受触摸类设备；`oobe_input_open()` 统计 `touch_devs`。
- `oobe_input_event(ui, devs, n, type, code, value)`：type-B 多指协议（`ABS_MT_SLOT/POSITION/TRACKING_ID`
  + `BTN_TOUCH`）→ 需要 `oobe_touch_dev` 加鼠标状态。

## 2. 最小改动建议（三处）

### 2.1 设备探测：同时接受"相对坐标鼠标/键盘"

`oobe_probe_event()` 里，`EVIOCGBIT(0, 8)` 的 `evbits` 若不含 `EV_ABS`，再检查：
- 含 `EV_REL` 且 `EVIOCGBIT(EV_KEY)` 含 `BTN_LEFT` → 标记 `d->is_mouse = 1`，仍然打开并加入 devs；
- 键盘（含 `EV_KEY` 且 keybits 有 `KEY_ENTER`）可选支持方向键/回车，作为第三兜底。

### 2.2 结构体扩展

```c
struct oobe_touch_dev {
    int fd;
    int is_mouse;       /* 新增：1 = 相对坐标鼠标 */
    int x, y;           /* 新增：鼠标光标的绝对坐标（面板像素） */
    int btn;            /* 新增：当前按键状态 */
    /* 现有：absmin/absmax、tracking 等保持不变 */
};
```

### 2.3 事件解析

在 `oobe_input_event()` 开头按设备类型分流：

```c
if (dev->is_mouse) {
    switch (type) {
    case EV_REL:   /* 2 */
        if (code == REL_X) dev->x += value;      /* REL_X=0 */
        if (code == REL_Y) dev->y += value;      /* REL_Y=1 */
        if (dev->x < 0) dev->x = 0;
        if (dev->y < 0) dev->y = 0;
        if (dev->x >= (int)s->width) dev->x = (int)s->width - 1;
        if (dev->y >= (int)s->height) dev->y = (int)s->height - 1;
        break;
    case EV_KEY:   /* 1 */
        if (code == BTN_LEFT /*0x110*/) {        /* 按键按下/抬起 = 一次点击 */
            if (value) { /* 等价于触摸 down: 使用 (dev->x, dev->y) 做 UI 命中测试 */
                oobe_pointer_down(ui, dev->x, dev->y);
            } else {
                oobe_pointer_up(ui, dev->x, dev->y);
            }
        }
        break;
    case EV_SYN:   /* 0: SYN_REPORT 后刷新光标/重绘 */
        oobe_draw_cursor_if_needed(ui, dev->x, dev->y, dev->btn);
        break;
    }
    return;
}
/* 原有触摸解析保持不变 */
```

实现等价性：`oobe_pointer_down/up` 就是现有触摸路径里"得到 (x,y) 后做元素 hit-test / 切页"的那段逻辑，
把它从 ABS 处理中抽成函数即可复用；键盘可选映射 `KEY_LEFT/KEY_RIGHT/KEY_ENTER` 到"上一项/下一项/确认"。

## 3. 光标绘制

在 `oobe_render_page()` 之后叠加一个小十字/箭头（OOBE 已有 `oobe_disc`/`oobe_ring` 原语，
画 9x9 白色圈 + 中心点即可），仅在鼠标设备存在时绘制；每次 SYN 后局部重绘。

## 4. 风险

- recovery 下 OTG host 模式未验证：若 dwc3 停在 peripheral/suspend、或 PMIC 角色切换未配置，
  插鼠标不会出现 input 设备；需先确认（读 recovery kmsg）。
- 若 host 模式可通，USB 鼠标事件与触摸完全独立，是 T1 失败后的可靠备选（改动约 60–100 行）。
- 不要用 `/dev/input/mice`（CONFIG_INPUT_MOUSEDEV=n，不存在）。
