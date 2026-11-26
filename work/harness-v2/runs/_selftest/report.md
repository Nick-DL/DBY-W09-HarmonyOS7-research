# H7 harness-v2 evidence report —`selftest-ds59`

- generated: 2026-11-08T17:17:34+08:00
- evidence dir: `/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/harness-v2/runs/_selftest/raw`

## 1. Evidence files

| file | size | sha256(16) |
|---|---:|---|
| kmsg (`h7-kmsg-ds.txt`) | 839634 | `9ac806b1545c1299` |
| snap (`h7-snap-ds.txt`) | 584096 | `dc9c0d7c8cc90b82` |
| preinit_status (`preinit-status.txt`) | 962 | `764e31202f19f416` |
| diag (`diag.txt`) | 9543 | `986b9c4452cd159a` |
| test_log (`test-h7-ds59.log`) | 18329 | `5fedf792c049e56f` |
| ppm (`fb-snap.ppm`) | 3072016 | `654794aa33740501` |

## 2. harness-v2 probe results

| log | size | PLAN_START | PLAN_DONE |
|---|---:|---|---|
| probe-smoke.log | 540 | True | True |

- max probe time: 15000 ms; SNAP steps: 1
- markers: T+1000 probe_runner_up, T+15000 smoke_done

### EXEC_H7 results

| T+(ms) | program | result | log |
|---:|---|---|---|
| 8000 | `/system/bin/param` | exit code=0 | `probe-exec-1.log` |

## 3. Kernel log (`h7-kmsg-ds.txt`)

- lines=7618, kernel-time 0.000s .. 281.079s
- wall clock: ? .. 2026:11:08 08:00:40
- pattern counts: boot=3, stage=3, deadman=1, h7probe=0, h7mlog=233, service=0, avc=0, binder=0, panic=7, wdt=315, reboot=19

### Key timeline

| kernel time | pid:comm | message |
|---:|---|---|
| 0.000s | 0:swapper | Booting Linux on physical CPU 0x0000000000 [0x51df805e] |
| 0.000s | 0:swapper | Linux version 4.19.157-perf+ (HarmonyOS@localhost) (clang version 10.0.7 for Android NDK, GNU ld (binutils-2.27-bd24d23f) 2.27.0.20170315) #1 SMP PREEMPT Tue May 21 16:03:09 CST 2024 |
| 0.000s | 0:swapper | Machine model: Huawei Technologies, Inc. DBY-W09 |
| 0.000s | 0:swapper | [HIMNTN/I]main_reason_print: main_reason_print: reboot_reason=AP_S_PANIC |
| 0.111s | 1:swapper/0 | msm_watchdog 17c10000.qcom,wdt: wdog absent resource not present
 SUBSYSTEM=platform
 DEVICE=+platform:17c10000.qcom,wdt |
| 0.111s | 1:swapper/0 | msm_watchdog 17c10000.qcom,wdt: MSM Watchdog Initialized
 SUBSYSTEM=platform
 DEVICE=+platform:17c10000.qcom,wdt |
| 0.605s | 1:swapper/0 | Call trace: |
| 0.611s | 1:swapper/0 | [I/reboot_wdt] reboot_wdt_module_init |
| 0.761s | 1:swapper/0 | Call trace: |
| 0.762s | 1:swapper/0 | Call trace: |
| 0.868s | 1:swapper/0 | [I/rt8979_bc12] rt8979_set_intb_watchdog wdt = 1000 0x03 |
| 0.917s | 1:swapper/0 | Call trace: |
| 0.930s | 1:swapper/0 | [E/power_dts] direct_charge_para: prop adapter_watchdog_time read fail, set default 3 |
| 0.996s | 1:swapper/0 | Call trace: |
| 0.996s | 1:swapper/0 | Call trace: |
| 0.997s | 1:swapper/0 | Run /init as init process |
| 0.997s | 1:init | [H7MLOG] h7-direct-secondstage start pid = 1 |
| 0.999s | 1:init | [H7MLOG] bcb clear = 1024 |
| 0.999s | 1:init | [H7MLOG] deadman-armed = 280 |
| 1.000s | 1:init | hungtask_userlist process 1 kicked |
| 1.000s | 1:init | [H7MLOG] hungtask kick first = 4 |
| 1.000s | 1:init | [H7MLOG] hungtask enable: |
| 1.001s | 1:init | hungtask_userlist    Pid  Current(sec)  Expired(sec)\x0a |
| 1.001s | 1:init | hungtask_base wrong value while writing hungtask enable |
| 1.001s | 1:init | hungtask_userlist process 1 set to disable |
| 1.002s | 1:init | hungtask_userlist    Pid  Current(sec)  Expired(sec)\x0a |
| 1.003s | 601:init | hungtask_userlist process 601 set to enable, timeout=30 |
| 1.003s | 601:init | hungtask_userlist process 601 kicked |
| 2.050s | 81:kworker/5:1 | pm8150b_charger: wdog_bark_irq_handler: IRQ: determine-initial-status |
| 2.050s | 81:kworker/5:1 | pm8150b_charger: wdog_snarl_irq_handler: IRQ: determine-initial-status |
| 2.534s | 1:init | hungtask_userlist process 1 kicked |
| 2.534s | 631:init | hungtask_userlist process 631 kicked |
| 4.536s | 631:init | hungtask_userlist process 631 kicked |
| 5.003s | 601:init | hungtask_userlist process 601 kicked |
| 5.755s | 487:irq/521-wdog-sn | pm8150b_charger: wdog_snarl_irq_handler: IRQ: wdog-snarl |
| 6.000s | 629:init | [H7MLOG] drm2 nz = 84 |
| 6.000s | 629:init | [H7MLOG] drm2 nz = 67 |
| 6.000s | 629:init | [H7MLOG] drm2 nz = 95 |
| 6.001s | 629:init | [H7MLOG] drm2 nz = 72 |
| 6.001s | 629:init | [H7MLOG] drm2 nz = 0 |
| 6.537s | 631:init | hungtask_userlist process 631 kicked |
| 8.538s | 631:init | hungtask_userlist process 631 kicked |
| 9.003s | 601:init | hungtask_userlist process 601 kicked |
| 10.539s | 631:init | hungtask_userlist process 631 kicked |
| 11.004s | 629:init | [H7MLOG] drm2 nz = 95 |
| 11.004s | 629:init | [H7MLOG] drm2 nz = 70 |
| 11.004s | 629:init | [H7MLOG] drm2 nz = 69 |
| 11.005s | 629:init | [H7MLOG] drm2 nz = 78 |
| 11.005s | 629:init | [H7MLOG] drm2 nz = 67 |
| 12.540s | 631:init | hungtask_userlist process 631 kicked |
| 13.003s | 601:init | hungtask_userlist process 601 kicked |
| 13.901s | 487:irq/521-wdog-sn | pm8150b_charger: wdog_snarl_irq_handler: IRQ: wdog-snarl |
| 14.542s | 631:init | hungtask_userlist process 631 kicked |
| 16.544s | 631:init | hungtask_userlist process 631 kicked |
| 17.003s | 601:init | hungtask_userlist process 601 kicked |
| 17.812s | 488:irq/522-wdog-ba | pm8150b_charger: wdog_bark_irq_handler: IRQ: wdog-bark |
| 18.546s | 631:init | hungtask_userlist process 631 kicked |
| 20.548s | 631:init | hungtask_userlist process 631 kicked |
| 21.004s | 601:init | hungtask_userlist process 601 kicked |
| 22.048s | 487:irq/521-wdog-sn | pm8150b_charger: wdog_snarl_irq_handler: IRQ: wdog-snarl |
| 22.550s | 631:init | hungtask_userlist process 631 kicked |
| 23.268s | 1:init | [pid=1][Init][INFO][kickdog_init.c:79]Kickdog: OpenInitWatchdogFile |
| 24.552s | 631:init | hungtask_userlist process 631 kicked |
| 25.004s | 601:init | hungtask_userlist process 601 kicked |
| 26.553s | 631:init | hungtask_userlist process 631 kicked |
| 28.555s | 631:init | hungtask_userlist process 631 kicked |
| 29.004s | 601:init | hungtask_userlist process 601 kicked |
| 30.194s | 487:irq/521-wdog-sn | pm8150b_charger: wdog_snarl_irq_handler: IRQ: wdog-snarl |
| 30.556s | 631:init | hungtask_userlist process 631 kicked |
| 32.558s | 631:init | hungtask_userlist process 631 kicked |
| 33.004s | 601:init | hungtask_userlist process 601 kicked |
| 33.279s | 1:init | [pid=1][Init][INFO][kickdog_init.c:79]Kickdog: OpenInitWatchdogFile |
| 34.104s | 488:irq/522-wdog-ba | pm8150b_charger: wdog_bark_irq_handler: IRQ: wdog-bark |
| 34.559s | 631:init | hungtask_userlist process 631 kicked |
| 36.561s | 631:init | hungtask_userlist process 631 kicked |
| 37.004s | 601:init | hungtask_userlist process 601 kicked |
| 38.339s | 487:irq/521-wdog-sn | pm8150b_charger: wdog_snarl_irq_handler: IRQ: wdog-snarl |
| 38.563s | 631:init | hungtask_userlist process 631 kicked |
| 40.564s | 631:init | hungtask_userlist process 631 kicked |
| 41.004s | 601:init | hungtask_userlist process 601 kicked |
| 42.566s | 631:init | hungtask_userlist process 631 kicked |
| 43.291s | 1:init | [pid=1][Init][INFO][kickdog_init.c:79]Kickdog: OpenInitWatchdogFile |
| 44.568s | 631:init | hungtask_userlist process 631 kicked |
| 45.004s | 601:init | hungtask_userlist process 601 kicked |
| 46.485s | 487:irq/521-wdog-sn | pm8150b_charger: wdog_snarl_irq_handler: IRQ: wdog-snarl |
| 46.570s | 631:init | hungtask_userlist process 631 kicked |
| 48.571s | 631:init | hungtask_userlist process 631 kicked |
| 49.004s | 601:init | hungtask_userlist process 601 kicked |
| 50.396s | 488:irq/522-wdog-ba | pm8150b_charger: wdog_bark_irq_handler: IRQ: wdog-bark |
| 50.573s | 631:init | hungtask_userlist process 631 kicked |
| 52.575s | 631:init | hungtask_userlist process 631 kicked |
| 53.005s | 601:init | hungtask_userlist process 601 kicked |
| 53.303s | 1:init | [pid=1][Init][INFO][kickdog_init.c:79]Kickdog: OpenInitWatchdogFile |
| 54.577s | 631:init | hungtask_userlist process 631 kicked |
| 54.632s | 487:irq/521-wdog-sn | pm8150b_charger: wdog_snarl_irq_handler: IRQ: wdog-snarl |
| 56.579s | 631:init | hungtask_userlist process 631 kicked |
| 57.005s | 601:init | hungtask_userlist process 601 kicked |
| 58.581s | 631:init | hungtask_userlist process 631 kicked |
| 60.583s | 631:init | hungtask_userlist process 631 kicked |
| 61.005s | 601:init | hungtask_userlist process 601 kicked |
| 62.585s | 631:init | hungtask_userlist process 631 kicked |
| 62.779s | 487:irq/521-wdog-sn | pm8150b_charger: wdog_snarl_irq_handler: IRQ: wdog-snarl |
| 63.315s | 1:init | [pid=1][Init][INFO][kickdog_init.c:79]Kickdog: OpenInitWatchdogFile |
| 64.586s | 631:init | hungtask_userlist process 631 kicked |
| 65.005s | 601:init | hungtask_userlist process 601 kicked |
| 66.588s | 631:init | hungtask_userlist process 631 kicked |
| 66.690s | 488:irq/522-wdog-ba | pm8150b_charger: wdog_bark_irq_handler: IRQ: wdog-bark |
| 68.590s | 631:init | hungtask_userlist process 631 kicked |
| 69.005s | 601:init | hungtask_userlist process 601 kicked |
| 70.592s | 631:init | hungtask_userlist process 631 kicked |
| 70.927s | 487:irq/521-wdog-sn | pm8150b_charger: wdog_snarl_irq_handler: IRQ: wdog-snarl |
| 72.594s | 631:init | hungtask_userlist process 631 kicked |
| 73.005s | 601:init | hungtask_userlist process 601 kicked |
| 73.326s | 1:init | [pid=1][Init][INFO][kickdog_init.c:79]Kickdog: OpenInitWatchdogFile |
| 74.595s | 631:init | hungtask_userlist process 631 kicked |
| 76.597s | 631:init | hungtask_userlist process 631 kicked |
| 77.005s | 601:init | hungtask_userlist process 601 kicked |
| 78.599s | 631:init | hungtask_userlist process 631 kicked |
| 79.074s | 487:irq/521-wdog-sn | pm8150b_charger: wdog_snarl_irq_handler: IRQ: wdog-snarl |
| 80.600s | 631:init | hungtask_userlist process 631 kicked |

## 4. HiLog capture

- no hilog.bin or empty (H7 init did not reach HiLog bind, or capture loss)

## 5. Process / mount snapshot

- snapshot sections: 222; process snapshots: 28
- mounts at last snapshot: 100
  - `rootfs / rootfs ro,nodev,size=2721260k,nr_inodes=680315 0 0`
  - `proc /proc proc rw,relatime 0 0`
  - `sysfs /sys sysfs rw,relatime 0 0`
  - `debugfs /mnt/dbg debugfs rw,relatime,mode=755 0 0`
  - `/dev/sda10 /mnt/cache ext4 rw,relatime 0 0`
  - `/dev/sda40 /mnt/data f2fs rw,relatime,background_gc=on,discard,no_heap,user_xattr,inline_xattr,acl,inline_data,inline_dentry,extent_cache,mode=adaptive,active_l`
  - `/dev/loop0 /mnt/sysro erofs ro,relatime,user_xattr,lz4asm 0 0`
  - `tmpfs /mnt/ovl tmpfs rw,relatime,size=262144k,nr_inodes=728538,mode=755 0 0`
  - `overlay /usr overlay rw,relatime,lowerdir=/mnt/sysro,upperdir=/mnt/ovl/upper,workdir=/mnt/ovl/work 0 0`
  - `/dev/sda10 /usr/cache ext4 rw,relatime 0 0`
  - `/dev/loop1 /usr/vendor erofs ro,relatime,user_xattr,lz4asm 0 0`
  - `/dev/loop2 /usr/chip_prod erofs ro,relatime,user_xattr,lz4asm 0 0`
  - `/dev/loop3 /usr/sys_prod erofs ro,relatime,user_xattr,lz4asm 0 0`
  - `/dev/loop4 /usr/cust erofs ro,relatime,user_xattr,lz4asm 0 0`
  - ... (100 total)
- PROCESS TOTAL over time: 504, 517, 509, 510, 510, 510, 510, 510, 510, 510, 510, 510, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512
- process presence (snapshot occurrences): init x197, ueventd x27, watchdog_servic x1, hilogd x1, hmos_cust_carri x1, OS_FFRT_2_0 x1, OS_FFRT_Delay x1, OS_FFRT_2_1 x1, OS_FFRT_2_2 x1
- H7-related processes seen: hilogd, init
- last CHILD_STACKS block: 58 lines (see h7-snap-ds.txt for full)

## 6. Param helper / readback

- `param-bootevent.log` (54 B): `set persist.init.bootevent.enable true -> success`

## 7. Framebuffer snapshot

- 800x1280, mean RGB (14.0, 23.7, 37.5), non-black 100.00%, band mean (top/mid/bottom) (30.1, 21.3, 23.7)

![screen](screen-preview.png)


## 8. Test runner

- image hash from runner: `d2536c39f0a1bd3c8b8c0177df506d8a1e9c10280182bd85cb4798124ec58bde`
- runner result: **android** after **322s**
- deadman: 280s

## 9. Verdicts

| check | verdict |
|---|---|
| probe_image | PASS |
| probe_plan_done | PASS |
| h7_init_reached | PASS |
| service_start_seen | **FAIL** |
| hilog_seen | UNKNOWN |
| h7_children_seen | PASS |
| screen_nonblank | PASS |
| early_reset | PASS |

## 10. Suggested next step


_Generated by `work/harness-v2/collect/analyze_evidence.py`._