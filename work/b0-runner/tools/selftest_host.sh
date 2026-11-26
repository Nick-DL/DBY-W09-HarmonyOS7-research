#!/bin/bash
# Host self-test for the B0 runner logic (x86_64 + libc shims).
#
# It cannot run H7 aarch64 service binaries, but it exercises the *same* C code
# paths that matter on device:
#   - argv parsing (single-program mode with optional uid/log overrides)
#   - startup delay + --list-plan table selection (M2 multi-service feature)
#   - /dev repair (dev node attempts + binder symlink) with --devfix-prefix
#   - fork/exec + setuid/setgid/setgroups + env + cwd "/" + stdio redirection
#   - per-service log files, runner log, /proc sampling, exit-code recording
#
# Writes only under work/b0-runner/build/selftest/ and work/b0-runner/verification/.
# Run in WSL: bash work/b0-runner/tools/selftest_host.sh
set -eu

ROOT=${ROOT:-/mnt/d/MatePad11/HarmonyOS7-DBY-W09}
B0=$ROOT/work/b0-runner
SRC=$B0/src
OUT=$B0/build/selftest
VER=$B0/verification
CC=${CC:-clang}
CFLAGS="-DB0_HOST_TEST -O2 -Wall -Wextra -Wno-unused-parameter -I$SRC"

rm -rf "$OUT"
mkdir -p "$OUT" "$VER"

echo "=== [1/5] build host-mode runner + fake services ==="
$CC $CFLAGS -o "$OUT/b0runner_host" "$SRC/b0_runner.c" 2> "$OUT/compile-host.log" \
  || { echo "FAIL host compile"; cat "$OUT/compile-host.log"; exit 1; }
$CC -O2 -o "$OUT/fake_svc_exit7" "$SRC/fake_svc.c" 2> "$OUT/compile-fake.log" \
  || { echo "FAIL fake compile"; cat "$OUT/compile-fake.log"; exit 1; }
$CC -O2 -DB0_FAKE_DAEMON -o "$OUT/fake_svc_daemon" "$SRC/fake_svc.c" 2>> "$OUT/compile-fake.log" \
  || { echo "FAIL fake daemon compile"; cat "$OUT/compile-fake.log"; exit 1; }
echo "PASS host builds ($(stat -c %s "$OUT/b0runner_host") bytes)"

PASS=0
FAIL=0
note() { echo "$*" | tee -a "$OUT/selftest.log"; }
ok()   { PASS=$((PASS+1)); note "PASS $*"; }
bad()  { FAIL=$((FAIL+1)); note "FAIL $*"; }

check_contains() { # file needle label
  if grep -qF -- "$2" "$1"; then ok "$3"; else bad "$3 (missing: $2 in $(basename "$1"))"; fi
}
check_not_contains() {
  if grep -qF -- "$2" "$1"; then bad "$3 (unexpected: $2)"; else ok "$3"; fi
}

# ---------------------------------------------------------------- scenario A
echo "=== [2/5] scenario A: single program, uid=65534 override, exit code 7 ==="
A=$OUT/scenario-a
mkdir -p "$A/logs"
"$OUT/b0runner_host" --no-chroot --no-kmsg --delay-ms 0 --duration 6 --logdir "$A/logs" \
    "$OUT/fake_svc_exit7" 65534 "$A/logs/explicit-single.log" \
    > "$A/stdout.txt" 2>&1 || true
AR="$A/logs/b0-runner.log"
[ -f "$AR" ] && ok "runner log created" || bad "runner log missing"
check_contains "$AR" "mode=single" "runner records single mode"
check_contains "$AR" "delay_ms=0" "runner records delay_ms=0"
check_contains "$AR" "start name=fake_svc_exit7 pid=" "runner records start line"
check_contains "$AR" "single-config prog=$OUT/fake_svc_exit7 uid=65534 log=$A/logs/explicit-single.log" "single-config parsed uid+log"
check_contains "$AR" "uid=65534" "start line records uid 65534"
check_contains "$AR" "log=$A/logs/explicit-single.log" "argv[3] log override honoured"
check_contains "$AR" "code=7" "runner records exit code 7"
check_contains "$AR" "signal=0" "runner records normal exit"
check_contains "$AR" "summary started=1" "summary started=1"
SL="$A/logs/explicit-single.log"
[ -f "$SL" ] && ok "service log (argv[3] path) exists" || bad "service log missing"
check_contains "$SL" "uid=65534 euid=65534" "child runs as uid 65534"
check_contains "$SL" "gid=65534" "child primary gid 65534"
check_contains "$SL" "cwd=/" "child working directory is /"
check_contains "$SL" "env PATH=/system/bin:/bin:/vendor/bin" "env PATH passed"
check_contains "$SL" "env LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64" "env LD_LIBRARY_PATH passed"
check_contains "$SL" "env HOME=/" "env HOME passed"
[ -f "$A/logs/b0-status.txt" ] && ok "status file written" || bad "status file missing"
check_contains "$A/logs/b0-status.txt" "svc fake_svc_exit7" "status file lists service"
check_contains "$A/logs/b0-status.txt" "code=7" "status file has exit code"

# ---------------------------------------------------------------- scenario B
echo "=== [3/5] scenario B: daemon-style service -> alive sampling + exit 0 ==="
B=$OUT/scenario-b
mkdir -p "$B/logs"
"$OUT/b0runner_host" --no-chroot --no-kmsg --delay-ms 0 --duration 10 --logdir "$B/logs" \
    "$OUT/fake_svc_daemon" 65534 > "$B/stdout.txt" 2>&1 || true
BR="$B/logs/b0-runner.log"
check_contains "$BR" "mode=single" "daemon: single mode"
check_contains "$BR" "sample name=fake_svc_daemon" "daemon: /proc sample recorded"
check_contains "$BR" "alive=1" "daemon: alive observed"
check_contains "$BR" "binder=0" "daemon: binder fd count sampled"
check_contains "$BR" "children=" "daemon: children counter sampled"
check_contains "$BR" "uid=" "daemon: /proc/<pid>/status Uid line sampled"
check_contains "$BR" "code=0" "daemon: exit code 0 recorded"
check_contains "$BR" "summary alive=0" "daemon: summary alive=0 after exit"
check_contains "$B/logs/b0-fake_svc_daemon.log" "daemon sleeping 3s" "daemon: service log captured"

# ---------------------------------------------------------------- scenario C
echo "=== [4/5] scenario C: exec failure -> exec-fail + exit 127, early exit ==="
C=$OUT/scenario-c
mkdir -p "$C/logs"
"$OUT/b0runner_host" --no-chroot --no-kmsg --delay-ms 0 --duration 8 --logdir "$C/logs" \
    /nonexistent/b0-prog 0 > "$C/stdout.txt" 2>&1 || true
CR="$C/logs/b0-runner.log"
CL="$C/logs/b0-b0-prog.log"
check_contains "$CL" "exec-fail name=b0-prog" "exec failure recorded in service log"
check_contains "$CL" "errno=2" "exec failure errno=ENOENT(2)"
check_contains "$CR" "code=127" "failed exec exit code 127"
check_contains "$CR" "all-services-exited early" "early-exit after all services died"

# ---------------------------------------------------------------- scenario D
echo "=== [5/5] scenario D: --delay-ms, --list-plan, --devfix-prefix ==="
D=$OUT/scenario-d
mkdir -p "$D/logs"
T0=$(date +%s%N)
"$OUT/b0runner_host" --no-chroot --no-kmsg --delay-ms 1200 --duration 2 --logdir "$D/logs" \
    "$OUT/fake_svc_exit7" 0 > "$D/stdout.txt" 2>&1 || true
T1=$(date +%s%N)
DR="$D/logs/b0-runner.log"
check_contains "$DR" "delay_ms=1200" "delay flag parsed"
check_contains "$DR" "delay done" "delay actually executed"
if [ $(( (T1 - T0) / 1000000 )) -ge 1100 ]; then ok "delay took >=1.1s actual"; else bad "delay too short"; fi

echo "--- --list-plan (default table) ---"
"$OUT/b0runner_host" --list-plan --no-chroot --no-kmsg --logdir "$D/logs" > "$D/list-plan.out" 2>&1 || true
PL="$D/logs/b0-runner.log"
check_contains "$PL" "plan samgr path=/system/bin/samgr" "list-plan: samgr entry"
check_contains "$PL" "plan hdf_devmgr path=/system/bin/hdf_devmgr" "list-plan: hdf_devmgr entry"
check_contains "$PL" "plan render_service path=/system/bin/render_service" "list-plan: render_service entry"
check_contains "$PL" "plan foundation path=/system/bin/sa_main" "list-plan: foundation entry"
check_contains "$PL" "plan appspawn path=/system/bin/appspawn" "list-plan: appspawn entry"
check_contains "$PL" "plan appspawn path=/system/bin/appspawn uid=0 gids=1 caps=0 premkdir=8 socket=AppSpawn" "list-plan: appspawn socket/mkdir fields"
check_contains "$PL" "plan-disabled ueventd" "list-plan: ueventd disabled by default"
check_contains "$PL" "plan enabled=7" "list-plan: 7 enabled by default"
check_contains "$PL" "plan hdf_devmgr path=/system/bin/hdf_devmgr uid=3044" "list-plan: hdf uid"
check_contains "$PL" "plan foundation path=/system/bin/sa_main uid=5523" "list-plan: foundation uid"
check_contains "$PL" "plan render_service path=/system/bin/render_service uid=1003 gids=5 caps=1" "list-plan: render uid/gids/caps"

echo "--- --list-plan --only samgr ---"
: > "$PL"
"$OUT/b0runner_host" --list-plan --no-chroot --no-kmsg --only samgr --logdir "$D/logs" > /dev/null 2>&1 || true
check_contains "$PL" "plan samgr" "only-filter: samgr selected"
check_contains "$PL" "plan-disabled hdf_devmgr" "only-filter: hdf disabled"
check_contains "$PL" "plan enabled=1" "only-filter: exactly one enabled"

echo "--- --list-plan --skip foundation,render_service ---"
: > "$PL"
"$OUT/b0runner_host" --list-plan --no-chroot --no-kmsg --skip foundation,render_service --logdir "$D/logs" > /dev/null 2>&1 || true
check_contains "$PL" "plan-disabled foundation" "skip-filter: foundation disabled"
check_contains "$PL" "plan-disabled render_service" "skip-filter: render disabled"
check_contains "$PL" "plan samgr" "skip-filter: samgr still enabled"

echo "--- --devfix-prefix (fake root) ---"
E=$OUT/scenario-e
mkdir -p "$E/fakeroot/dev/binderfs" "$E/logs"
: > "$E/fakeroot/dev/binderfs/binder"
: > "$E/fakeroot/dev/binderfs/hwbinder"
"$OUT/b0runner_host" --no-chroot --no-kmsg --devfix-only --devfix-prefix "$E/fakeroot" \
    --logdir "$E/logs" > "$E/stdout.txt" 2>&1 || true
ER="$E/logs/b0-runner.log"
check_contains "$ER" "devfix summary created=" "devfix: summary line"
check_contains "$ER" "binderlink $E/fakeroot/dev/binder ret=" "devfix: binder symlink attempted"
[ -L "$E/fakeroot/dev/binder" ] && ok "devfix: /dev/binder symlink created" || bad "devfix: symlink missing"
if [ -L "$E/fakeroot/dev/binder" ]; then
  TGT=$(readlink "$E/fakeroot/dev/binder")
  [ "$TGT" = "binderfs/binder" ] && ok "devfix: symlink target binderfs/binder" || bad "devfix: wrong target $TGT"
fi
[ -d "$E/fakeroot/dev/unix/socket" ] && ok "devfix: /dev/unix/socket created" || bad "devfix: socket dir missing"

# ---------------------------------------------------------------- summary
echo
{
  echo "host selftest (M2): PASS=$PASS FAIL=$FAIL"
  echo "runner build: sha256=$(sha256sum "$OUT/b0runner_host" | cut -d' ' -f1)"
  echo "scenario A log: $AR"
  echo "scenario B log: $BR"
  echo "scenario C log: $CR"
  echo "scenario D log: $PL"
  echo "scenario E log: $ER"
} | tee "$VER/selftest-output.txt"
if [ "$FAIL" -ne 0 ]; then
  echo "SELFTEST FAILED ($FAIL failures)"
  exit 1
fi
echo "SELFTEST PASSED ($PASS checks)"
