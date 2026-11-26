#!/usr/bin/env python3
"""Print resource-index string neighborhoods for known OOBE keys, to curate EN copy."""
import re
from pathlib import Path

root = Path("/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui")
lines = [l.rstrip("\n").strip() for l in (root/"raw/resources-index-strings.txt").read_text(errors="replace").splitlines()]
keys = ["welcome","choose_language","setting_language","region_select","quick_setup","quick_setup_new_description",
        "quick_setup_skip","quick_setup_tip","quick_setup_tip_new","connecting_to_network","setting_up_system",
        "setting_font_size","enlarge_font_size","reduce_font_size","basic_services","enhance_services_page_title",
        "open_all_enhance_service","agreement_declaration","agree_continue_format","continue_format","details",
        "device_agreement_statement","device_permitted_agreement","harmony_os_privacy_statement",
        "harmony_os_privacy_statement_detail","enter_home","expand_and_continue","confirm_button","next_string",
        "back_string","reboot_device_button","reboot_device_tips","exit","exit_dialog_tips","cancel",
        "hwstartguide_title","outerpage_tips","welcome_info","loading_tips"]
idx = {}
for i,s in enumerate(lines):
    if s in keys and s not in idx:
        idx[s]=i
for k in keys:
    i=idx.get(k)
    if i is None:
        print(f"### {k}: KEY NOT FOUND"); continue
    print(f"### {k} @ {i}")
    for j in range(max(0,i-12), min(len(lines), i+13)):
        s=lines[j]
        if not s: continue
        mark=">>" if j==i else "  "
        print(f"  {mark} [{j}] {s[:140]}")
    print()
