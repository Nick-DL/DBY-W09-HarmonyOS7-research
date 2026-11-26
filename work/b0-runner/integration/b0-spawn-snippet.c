/*
 * b0-spawn-snippet.c -- reference copy of the preinit hook injected by
 * integration/patch_b0_runner.py (kept here for review; the patcher embeds the
 * same text). It is NOT compiled standalone -- it must be placed inside
 * h7_preinit_vNN.c just before the final
 *
 *     /* chroot and exec the H7 second-stage init as PID1 *\/
 *
 * block (the patcher does this automatically). It relies on the helpers that
 * already exist in h7_preinit: sys1/sys3/sys6, SYS_clone/SYS_execve/SYS_exit,
 * SIGCHLD and mlog().
 *
 * Integration steps (see integration/README-integration.md):
 *   1. bash tools/build_b0_runner.sh --check        -> build/b0runner
 *   2. python3 integration/patch_b0_runner.py \
 *          --base work/boot-image/h7/h7_preinit_v64.c \
 *          --out  build/preinit_b0/h7_preinit_v64_b0.c
 *   3. pack an initramfs with:
 *          /init          <- compiled patched preinit
 *          /b0runner      <- build/b0runner (mode 0755)
 *          (/b0-runner.args optional)
 *          + the usual LD_PRELOAD stubs and /h7probe (harness-v2)
 *      tools/build_b0_image.sh does steps 1-3 and splices the stock
 *      recovery_ramdisk header.
 *
 * Notes:
 *   - The hook runs before chroot, so the runner sees the preinit root
 *     (/usr = H7 root, /mnt/cache = recovery cache) and does the chroot itself.
 *   - The runner stays alive as a child of PID1 (H7 init). It is NOT an init
 *     service, so init will not restart/kill it; it exits after --duration
 *     (default 120s) and leaves the spawned services running.
 *   - Keep this block identical to the patcher's HOOK template (checked by
 *     verification/check_integration.sh).
 */
    /* ===== B0RUNNER_HOOK: spawn the B0 side-car service runner ================
     * Runs as a child of PID1 in the pre-chroot root. It waits for the H7 init
     * param service (/usr/dev/unix/socket/paramservice), chroots to /usr and
     * fork/execs the services listed in its built-in table (default: samgr;
     * --all adds ueventd). This bypasses the broken init ServiceStart path.
     * Optional tuning: /b0-runner.args in the initramfs root.
     * Evidence: /mnt/cache/h7-bringup/b0-runner.log, b0-<svc>.log, b0-status.txt
     * ====================================================================== */
    {
        i64 b0_pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (b0_pid == 0) {
            char *b0_av[2];
            b0_av[0] = (char *)"/b0runner";
            b0_av[1] = 0;
            char *b0_env[3];
            b0_env[0] = (char *)"PATH=/";
            b0_env[1] = (char *)"HOME=/";
            b0_env[2] = 0;
            sys3(SYS_execve, (i64)b0_av[0], (i64)b0_av, (i64)b0_env);
            sys1(SYS_exit, 0);
        }
        mlog("b0runner pid", b0_pid);
    }
