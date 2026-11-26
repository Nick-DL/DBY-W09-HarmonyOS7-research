#!/bin/bash
# Offline integration checks for the B0 runner deliverable (no device).
#
# Verifies:
#   1. service table is in sync with generator + matches mini-init-design/donor;
#   2. the probe plan is accepted by harness-v2's plan validator;
#   3. the B0-patched preinit can be chained into harness-v2's build_probe_image
#      pipeline (patch_init_c.py finds its anchor on top of our hook) and the
#      doubly-patched source still compiles;
#   4. the built image passes tools/verify_b0_image.py.
#
# Writes: verification/integration-check.txt (+ keeps the other check outputs).
# Run in WSL: bash work/b0-runner/tools/verify_integration.sh
set -u

ROOT=${ROOT:-/mnt/d/MatePad11/HarmonyOS7-DBY-W09}
B0=$ROOT/work/b0-runner
HV2=$ROOT/work/harness-v2
BI=$ROOT/work/boot-image
VER=$B0/verification
CHK=$B0/build/verify
CLANG=${CLANG:-clang}
CFLAGS="-target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector \
        -fno-builtin -fuse-ld=lld -Wl,-e,_start"
# default to the newest built image dir (b0-m2, ...)
TAG=${TAG:-$(ls -d "$B0"/build/image-* 2>/dev/null | sort | tail -1 | sed 's|.*/image-||')}
TAG=${TAG:-b0-m2}
IMGDIR=$B0/build/image-$TAG
PLAN=$B0/plans/b0-m2-probe-plan.txt
DEADMAN=${DEADMAN:-200}
# B0-only patched source (before the harness-v2 hook is chained on top)
PATCHED=$IMGDIR/h7_preinit_${TAG}_b0.c
IMG=$(ls "$IMGDIR"/recovery_ramdisk-*.img 2>/dev/null | head -1)
mkdir -p "$CHK" "$VER"
rm -rf "$CHK"
mkdir -p "$CHK"
LOG=$VER/integration-check.txt
: > "$LOG"
FAILS=0

note() { echo "$*" | tee -a "$LOG"; }
ok()   { note "PASS $*"; }
bad()  { note "FAIL $*"; FAILS=$((FAILS+1)); }
run()  { echo "\$ $*" >> "$LOG"; "$@" >> "$LOG" 2>&1; }

echo "=== [1/4] service table checks ==="
if python3 "$B0/scripts/gen_service_table.py" --check > "$CHK/gen-check.txt" 2>&1; then
  ok "service_table.h matches generator (idempotent)"
else
  bad "service_table.h is out of date"; cat "$CHK/gen-check.txt" | tee -a "$LOG"
fi
if python3 "$B0/scripts/check_service_table.py" > "$CHK/table-check.txt" 2>&1; then
  ok "service table matches mini-init-design + donor passwd/group"
else
  bad "service table check failed"; cat "$CHK/table-check.txt" | tee -a "$LOG"
fi

echo "=== [2/4] probe plan validation (harness-v2 validate_plan.py) ==="
if [ -f "$HV2/tools/validate_plan.py" ]; then
  if python3 "$HV2/tools/validate_plan.py" "$PLAN" --deadman "$DEADMAN" >> "$LOG" 2>&1; then
    ok "probe plan accepted by harness-v2 validator"
  else
    bad "probe plan rejected by harness-v2 validator"
  fi
else
  note "WARN harness-v2 validate_plan.py missing; skipped (not fatal)"
fi

echo "=== [3/4] harness-v2 chaining: patch_init_c.py on top of the B0 patch ==="
if [ -f "$PATCHED" ] && [ -f "$HV2/tools/patch_init_c.py" ]; then
  if python3 "$HV2/tools/patch_init_c.py" --base "$PATCHED" \
        --out "$CHK/h7_preinit_chained.c" --deadman "$DEADMAN" >> "$LOG" 2>&1; then
    ok "harness-v2 patch_init_c.py accepted the B0-patched preinit as base"
  else
    bad "harness-v2 chaining failed (anchor lost?)"
  fi
  CN=$(grep -c 'B0RUNNER_HOOK' "$CHK/h7_preinit_chained.c" 2>/dev/null || true)
  HN=$(grep -c 'HARNESS_V2_PROBE_HOOK' "$CHK/h7_preinit_chained.c" 2>/dev/null || true)
  [ "$CN" = "1" ] && ok "chained source keeps exactly one B0 hook" || bad "chained B0 hook count=$CN"
  [ "$HN" = "1" ] && ok "chained source has the harness-v2 probe hook" || bad "chained harness hook count=$HN"
  if $CLANG $CFLAGS -I"$BI/h7" -o "$CHK/init_chained" "$CHK/h7_preinit_chained.c" 2> "$CHK/compile-chained.log"; then
    ok "chained (B0+h7probe) preinit compiles"
    file "$CHK/init_chained" >> "$LOG" 2>&1
  else
    bad "chained preinit compile failed"; tail -20 "$CHK/compile-chained.log" | tee -a "$LOG"
  fi
else
  note "WARN patched preinit or patch_init_c.py missing; run tools/build_b0_image.sh first"
  bad "chaining check could not run"
fi

echo "=== [4/4] built image verification ==="
if python3 "$B0/tools/verify_b0_image.py" --image "$IMG" > "$CHK/image-check.txt" 2>&1; then
  ok "built recovery image passes image verification"
  grep -E '^(INFO|RESULT)' "$CHK/image-check.txt" | tee -a "$LOG"
else
  bad "image verification failed"; cat "$CHK/image-check.txt" | tee -a "$LOG"
fi

echo
if [ "$FAILS" -ne 0 ]; then
  note "RESULT: FAIL (fails=$FAILS)"
  exit 1
fi
note "RESULT: PASS (all integration checks)"
