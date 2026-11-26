import io, sys
p = r"D:\MatePad11\HarmonyOS7-DBY-W09\work\run_samgr_permission_device.sh"
s = io.open(p, encoding="utf-8").read()

def rep(old, new, count=1):
    global s
    n = s.count(old)
    if n != count:
        raise SystemExit(f"expected {count} occurrence(s), found {n}:\n{old[:200]}")
    s = s.replace(old, new)

# A) composer trace library selection
rep('|| [ "$phase" = samgr-handlerhit-step ] || [ "$phase" = samgr-token ]',
    '|| [ "$phase" = samgr-handlerhit-step ] || [ "$phase" = samgr-said-step ] || [ "$phase" = samgr-permissionbranch-step ] || [ "$phase" = samgr-permission-nop-connect ] || [ "$phase" = samgr-token ]')

# B) samgr_source mapping
rep('''if [ "$phase" = samgr-handlerhit-step ]; then
    samgr_source=/data/local/tmp/h7-samgr-handlerhit-entry-probe
fi''',
'''if [ "$phase" = samgr-handlerhit-step ]; then
    samgr_source=/data/local/tmp/h7-samgr-handlerhit-entry-probe
fi
if [ "$phase" = samgr-said-step ]; then
    samgr_source=/data/local/tmp/h7-samgr-said-entry-probe
fi
if [ "$phase" = samgr-permissionbranch-step ]; then
    samgr_source=/data/local/tmp/h7-samgr-permissionbranch-entry-probe
fi
if [ "$phase" = samgr-permission-nop-connect ]; then
    samgr_source=/data/local/tmp/h7-samgr-permission-nop
fi''')

# C) sha256sum condition
rep('''|| [ "$phase" = samgr-tokenaccept-step ] || [ "$phase" = samgr-handlerhit-step ]; then
    sha256sum "$root/system/bin/samgr"''',
'''|| [ "$phase" = samgr-tokenaccept-step ] || [ "$phase" = samgr-handlerhit-step ] || [ "$phase" = samgr-said-step ] || [ "$phase" = samgr-permissionbranch-step ] || [ "$phase" = samgr-permission-nop-connect ]; then
    sha256sum "$root/system/bin/samgr"''')

# D) early tracer block
rep('''if [ "$phase" = samgr-entry-step ] || [ "$phase" = samgr-getentry-step ] || [ "$phase" = samgr-loadremote-step ] || [ "$phase" = samgr-tokenaccept-step ] || [ "$phase" = samgr-handlerhit-step ]; then
    if [ "$phase" = samgr-entry-step ]; then''',
'''if [ "$phase" = samgr-entry-step ] || [ "$phase" = samgr-getentry-step ] || [ "$phase" = samgr-loadremote-step ] || [ "$phase" = samgr-tokenaccept-step ] || [ "$phase" = samgr-handlerhit-step ] || [ "$phase" = samgr-said-step ] || [ "$phase" = samgr-permissionbranch-step ]; then
    if [ "$phase" = samgr-entry-step ]; then''')

rep('''    else
        early_samgr_probe_log="$root/samgr-handlerhit-probe.log"
        early_bp_original=f9401535
    fi''',
'''    elif [ "$phase" = samgr-handlerhit-step ]; then
        early_samgr_probe_log="$root/samgr-handlerhit-probe.log"
        early_bp_original=f9401535
    elif [ "$phase" = samgr-said-step ]; then
        early_samgr_probe_log="$root/samgr-said-probe.log"
        early_bp_original=53187c08
    else
        early_samgr_probe_log="$root/samgr-permissionbranch-probe.log"
        early_bp_original=36000880
    fi''')

# E) main run list
rep('|| [ "$phase" = samgr-tokenaccept-step ] || [ "$phase" = samgr-handlerhit-step ] || [ "$phase" = token ]',
    '|| [ "$phase" = samgr-tokenaccept-step ] || [ "$phase" = samgr-handlerhit-step ] || [ "$phase" = samgr-said-step ] || [ "$phase" = samgr-permissionbranch-step ] || [ "$phase" = samgr-permission-nop-connect ] || [ "$phase" = token ]')

# F) client branch list (before sleep 16)
rep('''|| [ "$phase" = samgr-tokenaccept-step ] || [ "$phase" = samgr-handlerhit-step ]; then
        sleep 16''',
'''|| [ "$phase" = samgr-tokenaccept-step ] || [ "$phase" = samgr-handlerhit-step ] || [ "$phase" = samgr-said-step ] || [ "$phase" = samgr-permissionbranch-step ] || [ "$phase" = samgr-permission-nop-connect ]; then
        sleep 16''')

# G) generic-proxy client branch
rep('''        if [ "$phase" = samgr-entry-step ] || [ "$phase" = samgr-getentry-step ] || [ "$phase" = samgr-loadremote-step ] || [ "$phase" = samgr-tokenaccept-step ] || [ "$phase" = samgr-handlerhit-step ]; then
            "$helper" -b "$root/lib64/samgr-proxy-generic-probe.so" \\''',
'''        if [ "$phase" = samgr-entry-step ] || [ "$phase" = samgr-getentry-step ] || [ "$phase" = samgr-loadremote-step ] || [ "$phase" = samgr-tokenaccept-step ] || [ "$phase" = samgr-handlerhit-step ] || [ "$phase" = samgr-said-step ] || [ "$phase" = samgr-permissionbranch-step ]; then
            "$helper" -b "$root/lib64/samgr-proxy-generic-probe.so" \\''')

# H) final grep blocks
rep('''if [ "$phase" = samgr-handlerhit-step ]; then
    echo '=== SAMgr handler lookup hit probe ==='
    grep -aE 'TRACE (mt breakpoint|mt single_step|final)|FAULT' \\
        "$root/samgr-handlerhit-probe.log" | tail -60 || true
fi''',
'''if [ "$phase" = samgr-handlerhit-step ]; then
    echo '=== SAMgr handler lookup hit probe ==='
    grep -aE 'TRACE (mt breakpoint|mt single_step|final)|FAULT' \\
        "$root/samgr-handlerhit-probe.log" | tail -60 || true
fi
if [ "$phase" = samgr-said-step ]; then
    echo '=== SAMgr CheckSystemAbilityImmeInner requested SA id probe ==='
    grep -aE 'TRACE (mt breakpoint|mt single_step|final)|FAULT' \\
        "$root/samgr-said-probe.log" | tail -120 || true
fi
if [ "$phase" = samgr-permissionbranch-step ]; then
    echo '=== SAMgr CheckSystemAbilityImmeInner permission branch probe ==='
    grep -aE 'TRACE (mt breakpoint|mt single_step|final)|FAULT' \\
        "$root/samgr-permissionbranch-probe.log" | tail -120 || true
fi''')

io.open(p, "w", encoding="utf-8", newline="\n").write(s)
print("patched", p, "chars", len(s))
