#!/usr/bin/env python3
"""H7 composer VDI C-ABI prototype generator (v3, final).

Outputs: prototype/include/composer_c_abi.h, prototype/src/composer_stubs.inc,
abi/prototype_export_target.txt
"""
import os
import re
import subprocess

ROOT = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-vdi"
BRIDGE = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/refs/samsung/SM-G986N-Rom-Space/patches/harmonyos6/display/composer_c_bridge.cpp"
VDI_EXPORTS = os.path.join(ROOT, "abi", "composer_vdi_exported.txt")
SERVICE = "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/composer-probe-root/vendor/lib64/libdisplay_composer_service_1.5.z.so"
OUT_H = os.path.join(ROOT, "prototype", "include", "composer_c_abi.h")
OUT_STUBS = os.path.join(ROOT, "prototype", "src", "composer_stubs.inc")
OUT_TARGET = os.path.join(ROOT, "abi", "prototype_export_target.txt")

REAL = {
    "InitDisplay", "DeinitDisplay", "RegHotPlugCallback", "GetDisplayCapability",
    "GetDisplaySupportedModes", "GetDisplayMode", "SetDisplayMode",
    "GetDisplayPowerStatus", "SetDisplayPowerStatus", "GetDisplayBacklight",
    "SetDisplayBacklight", "GetDisplayProperty", "SetDisplayProperty",
    "SetDisplayClientCrop", "SetDisplayClientBuffer", "SetDisplayClientDamage",
    "SetDisplayVsyncEnabled", "RegDisplayVBlankCallback", "GetDisplayReleaseFence",
    "Commit", "CreateLayer", "DestroyLayer", "PrepareDisplayLayers",
    "SetLayerAlpha", "SetLayerRegion", "SetLayerCrop", "SetLayerZorder",
    "SetLayerPreMulti", "SetLayerTransformMode", "SetLayerDirtyRegion",
    "SetLayerVisibleRegion", "SetLayerBuffer", "SetLayerCompositionType",
    "SetLayerBlendType", "SetLayerMaskInfo", "SetLayerColor",
    "RegSeamlessChangeCallback", "GetDisplayVBlankPeriod", "RegRefreshCallback",
    "GetDisplaySupportedColorGamuts", "GetHDRCapabilityInfos",
    "RegDisplayVBlankIdleCallback", "RegHwcEventCallback", "SetDisplayConstraint", "GetDisplayCompChange",
    "GetSupportedLayerPerFrameParameterKey", "SetLayerPerFrameParameter",
}

H7_EXTRA = [
    "ClearDisplayClientBuffer", "ClearLayerBuffer", "CommitTunnelLayer",
    "EnableHardwareCursorStats", "FastPresent", "GetDisplayClientTargetProperty",
    "GetDisplayConnectionType", "GetDisplayIdentificationData", "GetDisplayVCPFeature",
    "GetDumpInfo", "GetHardwareCursorStats", "GetLayerColor", "GetPanelPowerStatus",
    "GetSupportLayerType", "RegHwcEventCallback", "SetDisplayActiveRegion",
    "SetDisplayColorGamut", "SetDisplayPerFrameParameter", "SetDisplayVCPFeature",
    "SetTunnelLayerBuffer", "SetTunnelLayerId", "SetTunnelLayerPosition",
    "SetTunnelLayerProperty", "UpdateConfig", "UpdateHardwareCursor",
    "VdiClearResources", "VdiReadBack", "SetClientBufferCacheCount",
    "GetDisplaySupportedModesExt", "UpdateHardwareCursor", "InitDisplay", "DeinitDisplay",
]

CALLBACKS = ("HotPlugCallback", "VBlankCallback", "RefreshCallback",
             "SeamlessChangeCallback", "VBlankIdleCallback", "ModeCallback")


def clean_decl(p, idx):
    """Return a valid C++ parameter declaration for ABI param p."""
    p = p.strip()
    for ns in ("OHOS::HDI::Display::Composer::V1_0::", "OHOS::HDI::Display::Composer::V1_1::",
               "OHOS::HDI::Display::Composer::V1_2::", "OHOS::HDI::Display::Composer::", "V1_0::", "V1_1::", "V1_2::"):
        p = p.replace(ns, "")
    if "std::vector<" in p or "std::string" in p:
        return f"void* p{idx}"
    for cb in CALLBACKS:
        if cb in p:
            return f"void* p{idx}"
    # drop a trailing variable name if present
    toks = p.split()
    if len(toks) >= 2:
        last = toks[-1]
        if last.startswith("*") and len(last) > 1:
            toks = [toks[-2] + "*"]
        elif re.fullmatch(r"[A-Za-z_]\w*", last) and not last.endswith("*"):
            toks = toks[:-1]
    p = " ".join(toks)
    if p.endswith("&"):
        base = p[:-1].strip()
        if base.startswith("const "):
            return f"const {base[6:].strip()}* p{idx}"
        return f"{base}* p{idx}"
    return f"{p} p{idx}"


def main():
    bridge = open(BRIDGE, encoding="utf-8", errors="replace").read()
    sig = {}
    for m in re.finditer(r'extern "C" int32_t (\w+)\(([^;{}]*?)\)\s*\{', bridge):
        name, params = m.group(1), m.group(2)
        if "..." in params:
            sig[name] = []
            continue
        out, depth, cur = [], 0, ""
        for ch in params:
            if ch in "<([":
                depth += 1
            elif ch in ">)]":
                depth -= 1
            if ch == "," and depth == 0:
                out.append(cur.strip())
                cur = ""
            else:
                cur += ch
        if cur.strip():
            out.append(cur.strip())
        sig[name] = out

    sig["RegHwcEventCallback"] = ["void*", "void*"]
    # Verified WKI VDI calls (service 0x205fc..0x20608 and 0x31ee8..0x31efc).
    # HDI's cache-count/cache metadata are consumed by the service, not passed
    # to the VDI function table. Layer z-order has its own setter.
    sig["CreateLayer"] = ["uint32_t", "const LayerInfo&", "uint32_t&"]
    sig["SetLayerBuffer"] = ["uint32_t", "uint32_t", "const BufferHandle*", "int32_t"]
    vdi = [l.strip() for l in open(VDI_EXPORTS) if l.strip()]
    raw = subprocess.run(["strings", "-n", "4", SERVICE], capture_output=True).stdout.decode("latin1")
    socks = set(x.strip() for x in raw.splitlines())
    needed = [n for n in vdi if n in socks]

    names = sorted(set(list(sig.keys()) + H7_EXTRA + needed))
    hdr = ["/* Auto-generated (v3): H7 composer VDI C-ABI prototype (DBY). Apache-2.0. */",
           "#ifndef COMPOSER_C_ABI_H", "#define COMPOSER_C_ABI_H", '#include "oh_abi.h"', "",
           "#ifdef __cplusplus", 'extern "C" {', "#endif", ""]
    for n in names:
        params = sig.get(n)
        if not params:
            hdr.append(f"int32_t {n}();")
        else:
            hdr.append(f"int32_t {n}({', '.join(clean_decl(p, i) for i, p in enumerate(params))});")
    hdr += ["", "#ifdef __cplusplus", "}", "#endif", "#endif", ""]
    os.makedirs(os.path.dirname(OUT_H), exist_ok=True)
    open(OUT_H, "w").write("\n".join(hdr))

    stubs = ["/* auto-generated stubs for H7 composer VDI ABI surface */"]
    for n in names:
        if n in REAL:
            continue
        params = sig.get(n)
        if not params:
            stubs.append(f"int32_t {n}() {{ return -5; }}")
        else:
            stubs.append(f"int32_t {n}({', '.join(clean_decl(p, i) for i, p in enumerate(params))}) "
                         f"{{ return -5; }}")
    open(OUT_STUBS, "w").write("\n".join(stubs) + "\n")
    open(OUT_TARGET, "w").write("\n".join(names) + "\n")
    print(f"names={len(names)} real={len([n for n in names if n in REAL])} "
          f"needed_by_service={len(needed)} bridge_sig={len([n for n, v in sig.items() if v])}")


if __name__ == "__main__":
    main()


