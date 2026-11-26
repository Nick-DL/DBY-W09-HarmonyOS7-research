#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui
A=$OUT/assets
X=$OUT/extract/HwStartupGuide/full
RAW=$OUT/raw
mkdir -p "$A"/{fonts,specs,strings}
LOG=$OUT/raw/curate.log
: > "$LOG"
exec > >(tee -a "$LOG") 2>&1

echo "=== [1] fonts: clean + copy canonical HarmonyOS Sans set ==="
rm -f "$A/fonts/"*.ttf
ls "$SYS/fonts" | sort > "$A/fonts/font-list-h7-system-fonts.txt"
for f in HarmonyOS_Sans.ttf HarmonyOS_Sans_Condensed.ttf HarmonyOS_Sans_Condensed_Italic.ttf \
         HarmonyOS_Sans_Italic.ttf HarmonyOS_Sans_Digit.ttf HarmonyOS_Sans_Digit_Medium.ttf; do
  [ -f "$SYS/fonts/$f" ] && cp -f "$SYS/fonts/$f" "$A/fonts/" && echo "  copied $f"
done
cat > "$A/fonts/README.md" <<'EOF'
# H7 fonts (HarmonyOS Sans) — extracted from donor /system/fonts

copied here (HM7 donor `WKI-W10`, HarmonyOS 7 image, all files dated 2024-06-06):
- `HarmonyOS_Sans.ttf` (Regular, 342,076 B)
- `HarmonyOS_Sans_Italic.ttf`
- `HarmonyOS_Sans_Condensed.ttf`
- `HarmonyOS_Sans_Condensed_Italic.ttf`
- `HarmonyOS_Sans_Digit.ttf`, `HarmonyOS_Sans_Digit_Medium.ttf`

NOT copied (available in donor, size):
- `HarmonyOS_Sans_SC.ttf` (20,617,156 B, Simplified Chinese)
- `HarmonyOS_Sans_TC.ttf` (9,980,028 B, Traditional Chinese)
- `HYQiHeiL3.ttf` (20,983,272 B) + `HYQiHeiL3Ext.ttf` (3,332,008 B)
- `HMSymbolVF.ttf` (4,126,300 B, symbol variable font)
- `HMOSColorEmojiCompat.ttf` (16,819,640 B) etc.

Full H7 system font directory listing: `font-list-h7-system-fonts.txt` (many Noto fonts for scripts).
OOBE `HwStartupGuide` itself uses the system font stack (no font files inside the HAP); the UI is
English/default in the donor resource index, and Chinese/Japanese/etc. strings come from the same
font stack (HarmonyOS Sans SC/TC + Noto fallbacks).

License note: HarmonyOS Sans is Huawei proprietary, extracted from the donor image for the
DBY port research only; do not redistribute publicly.
EOF
ls -la "$A/fonts"

echo
echo "=== [2] curate zh-Hans strings (simplified-Chinese heuristic) ==="
python3 - "$OUT" <<'PY'
import re,sys
from pathlib import Path
root=Path(sys.argv[1]); src=root/"assets/strings/ui-strings-zh.txt"
lines=[l.strip() for l in src.read_text(encoding='utf-8',errors='replace').splitlines() if l.strip()]
# strings that contain at least one *simplified-only* or strongly-zh word
zh_words = ["选择","语言","设置","欢迎","继续","同意","条款","隐私","设备","服务","网络","地区",
            "字体","增强","完成","跳过","重启","加载","连接","屏幕","确认","取消","返回","下一",
            "开始","使用","声明","协议","用户","数据","位置","账户","云","备份","更新","升级",
            "关于","帮助","问题","信息","基本","功能","自动","发现","传输","认证","分析","通信",
            "运营商","电话","号码","发送","接收","拍照","启动","内容","个人","保护","相关","提供",
            "必要","机密性","操作","参照","方法","功能","列表","装置","终端","本机","简体"]
zh=[]; ja=[]
for s in lines:
    if any(w in s for w in zh_words):
        zh.append(s)
    else:
        ja.append(s)
(root/"assets/strings/ui-strings-zh-hans.txt").write_text('\n'.join(zh),encoding='utf-8')
(root/"assets/strings/ui-strings-cjk-other.txt").write_text('\n'.join(ja),encoding='utf-8')
print("zh-hans candidates:",len(zh)," other CJK:",len(ja))
print("zh sample:",zh[:25])
PY
head -40 "$A/strings/ui-strings-zh-hans.txt"

echo
echo "=== [3] curate English UI key->value map ==="
python3 - "$OUT" <<'PY'
import re,sys
from pathlib import Path
root=Path(sys.argv[1])
lines=[l.rstrip('\n').strip() for l in (root/"raw/resources-index-strings.txt").read_text(errors='replace').splitlines()]
keys=["welcome","welcome_info","welcome_info_pc","choose_language","setting_language","region_select",
      "quick_setup","quick_setup_new_description","quick_setup_skip","quick_setup_tip","quick_setup_tip_new",
      "connecting_to_network","setting_up_system","setting_font_size","setting_font_size_content1",
      "setting_font_size_content2","enlarge_font_size","reduce_font_size","screen_zoom_text_size",
      "accessibility_selected_language_item","vision_settings","display_mode_font_size_normal",
      "display_mode_font_size_large","display_mode_font_size_extra_large","display_mode_font_size_huge",
      "basic_services","enhance_services_page_title","open_all_enhance_service","agreement_declaration",
      "agree_continue_format","continue_format","details","device_agreement_statement",
      "device_permitted_agreement","harmony_os_privacy_statement","harmony_os_privacy_statement_detail",
      "enter_home","expand_and_continue","confirm_button","next_string","back_string","reboot_device_button",
      "reboot_device_tips","exit","exit_dialog_tips","cancel","loading_tips","hwstartguide_title",
      "outerpage_tips","edu_space_loading_title","edu_space_loading_desc","new_user_tips","start_new_user",
      "cancel_and_remove_this_user","ota_basic_service_update","ota_enhance_service_update"]
idx={}
for i,s in enumerate(lines): idx.setdefault(s,i)
def is_ui_text(s):
    if len(s)<3: return False
    if s in keys: return False
    if re.fullmatch(r'[a-z][a-z0-9_]+', s): return False
    if re.search(r'(resources/|\.(png|svg|jpg|mp4|json|js|html|css|ttf|abc)$)', s): return False
    if re.fullmatch(r'[#0-9A-Za-z_.]+', s): return False
    return bool(re.search(r'[A-Z]', s) and (' ' in s or s[-1] in '.:!?'))
out=[]
for k in keys:
    i=idx.get(k)
    if i is None: continue
    cands=[]
    for j in range(max(0,i-8), min(len(lines), i+9)):
        if j==i: continue
        s=lines[j]
        if is_ui_text(s): cands.append((abs(j-i), s))
    cands.sort()
    vals=[]
    for _,s in cands:
        if s not in vals: vals.append(s)
    if vals:
        out.append((k, vals[:3]))
    else:
        out.append((k, []))
(root/"assets/strings/key-value-map.tsv").write_text(
    "\n".join(k+"\t"+" | ".join(v) for k,v in out)+"\n",encoding='utf-8')
print("mapped keys:",len(out),"with value:",sum(1 for _,v in out if v))
for k,v in out[:60]:
    print(f"  {k}: {v[:2]}")
PY

echo
echo "=== [4] Lottie spec headers ==="
python3 - "$OUT" <<'PY'
import json,sys
from pathlib import Path
root=Path(sys.argv[1]); cfg=root/"assets/configs"
out={}
for name in ["language_animation.json","quick_setup_animate.json","quick_setup_animate_pad.json","quick_setup_animate_pc.json",
             "set_language_animage.json","set_language_animage_pc.json","setting_up_system_animage.json",
             "connecting_to_network_animage.json"]:
    p=cfg/name
    if not p.exists(): continue
    try: d=json.loads(p.read_text(encoding='utf-8'))
    except Exception as e:
        out[name]={"error":str(e)}; continue
    out[name]={
      "w":d.get("w"),"h":d.get("h"),"fr":d.get("fr"),"ip":d.get("ip"),"op":d.get("op"),
      "layers":len(d.get("layers",[]) or []),
      "assets":len(d.get("assets",[]) or []),
      "asset_images":[a.get("p") for a in (d.get("assets") or []) if isinstance(a,dict) and a.get("p")][:10],
      "fonts":[f.get("fName") for f in (d.get("fonts") or {}).get("list",[])][:10] if isinstance(d.get("fonts"),dict) else [],
      "chars":len(d.get("chars",[]) or []),
    }
(root/"assets/specs/lottie-specs.json").write_text(json.dumps(out,ensure_ascii=False,indent=1),encoding='utf-8')
for k,v in out.items(): print(k,"->",v)
PY

echo
echo "=== [5] regenerate MANIFEST ==="
python3 - "$OUT" <<'PY'
import hashlib,sys
from pathlib import Path
from PIL import Image
root=Path(sys.argv[1]); A=root/"assets"
rows=[]
for p in sorted(A.rglob('*')):
    if not p.is_file() or p.name=='MANIFEST.md': continue
    rel=p.relative_to(A); h=hashlib.sha256(p.read_bytes()).hexdigest(); dim=""
    if p.suffix.lower() in ('.png','.jpg','.jpeg'):
        try: im=Image.open(p); dim=f"{im.width}x{im.height}"
        except Exception: pass
    rows.append((str(rel),p.stat().st_size,dim,h))
lines=["# OOBE assets manifest (H7 HwStartupGuide v7.0.0.145, sha256 of HAP: 32e3e0a8...)","",
       "| file | bytes | dim | sha256 |","|---|---|---|---|"]
for rel,size,dim,h in rows: lines.append(f"| `{rel}` | {size} | {dim} | `{h}` |")
(A/"MANIFEST.md").write_text("\n".join(lines)+"\n",encoding='utf-8')
print("manifest rows:",len(rows))
PY
echo done
