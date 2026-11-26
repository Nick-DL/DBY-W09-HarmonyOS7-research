#!/bin/bash
# G4 survey 5: Skia/native-drawing CPU path, fonts, boot assets (.sut/mp4/PNG),
# bootanimation dependency graph, DBY vendor EGL/Vulkan/gralloc grep, preinit DRM code details.
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/data/h7-graphics-survey5.txt
exec > "$OUT" 2>&1
SYS=/var/tmp/w10sys
VEN=/var/tmp/w10mnt-vendor
PROD=/var/tmp/w10mnt-sys_prod
CHIP=/var/tmp/w10mnt-chip_prod
PROJ=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
G=$PROJ/work/graphics-line
TMP=/var/tmp/g4-survey5
mkdir -p "$TMP"

echo "############ A. Skia CPU / native drawing libs ############"
find "$SYS" "$VEN" -maxdepth 4 -type f \( -iname '*native_drawing*' -o -iname '*skia*' -o -iname '*particle*' -o -iname '*text*' \) 2>/dev/null | head -40
for lib in libnative_drawing.z.so libskia_canvaskit.z.so libparticle_cxx_rust.z.so libnative_window.z.so libnative_image.z.so; do
  f="$SYS/system/lib64/$lib"
  [ -f "$f" ] || f="$VEN/lib64/$lib"
  [ -f "$f" ] || { echo "MISSING $lib"; continue; }
  echo "=== $lib ($(stat -c%s "$f") B) ==="
  readelf -d "$f" 2>/dev/null | grep -E 'NEEDED|SONAME'
  strings -a "$f" | grep -iE 'raster|MakeRaster|SkBitmap|CPU|codec|png|jpeg|font|typeface|MakeFromEncoded|SkSurface|canvas|ColorSpace' | sort -u | head -40
done
echo

echo "############ B. fonts in donor ############"
ls -la "$SYS/system/fonts" 2>/dev/null | head -30
find "$SYS/system/fonts" -maxdepth 2 -type f 2>/dev/null | head -20
echo

echo "############ C. bootanimation dependency graph ############"
f="$SYS/system/bin/bootanimation"
echo "=== bootanimation ($(stat -c%s "$f") B) ==="
readelf -d "$f" 2>/dev/null | grep NEEDED
strings -a "$f" | grep -iE 'render_service|RSIRenderClient|particle|sut|bootpic|zip|png|jpeg|mp4|video|/system/etc|/sys_prod|/data/|config|screenshot|first frame|surface' | sort -u | head -120
echo

echo "############ D. .sut frame format ############"
unzip -o -q "$SYS/system/etc/particle01.zip" 'sut/0002.sut' -d "$TMP"
S="$TMP/sut/0002.sut"
if [ -f "$S" ]; then
  ls -la "$S"; file "$S"; xxd -l 96 "$S"
  echo "--- strings head ---"; strings -a -n 4 "$S" | head -10
  echo "--- try zlib/gzip decodes ---"
  python3 - "$S" <<'PY'
import sys, zlib, gzip, bz2, lzma
p=sys.argv[1]; d=open(p,'rb').read()
print('size', len(d), 'first bytes', d[:16].hex())
for name, fn in (('zlib', zlib.decompress), ('gzip', gzip.decompress), ('bz2', bz2.decompress), ('lzma', lzma.decompress)):
    try:
        out = fn(d)
        print(name, 'OK len', len(out), 'head', out[:16].hex())
        break
    except Exception as e:
        print(name, 'no:', type(e).__name__)
# try offset 16/32/64 zlib
for off in (8,16,32,64,128,256):
    try:
        out = zlib.decompress(d[off:])
        print('zlib@', off, 'OK len', len(out), 'head', out[:24].hex()); break
    except Exception:
        pass
PY
fi
echo

echo "############ E. boot video first frame feasibility ############"
command -v ffmpeg || echo "ffmpeg: absent"
command -v ffprobe || echo "ffprobe: absent"
python3 - <<'PY'
try:
    import PIL
    print('Pillow:', PIL.__version__)
except Exception as e:
    print('Pillow absent:', e)
PY
V="$PROD/etc/bootanimation/cust_bootvideo.mp4"
[ -f "$V" ] && { ls -la "$V"; strings -a "$V" | grep -iE 'avc|hevc|hvc1|mp4a|codec|ftyp|moov' | head -5; }
echo

echo "############ F. H7 logo/spinner images ############"
ls -la "$SYS/system/etc/settings/image/logo/" 2>/dev/null
mkdir -p "$TMP/png"
cp "$SYS/system/etc/settings/image/logo/"*.png "$TMP/png/" 2>/dev/null
unzip -o -q "$SYS/system/etc/transitionpic.zip" 'transition_pic/loading 24dp_0000.png' -d "$TMP" 2>/dev/null
cp "$TMP/transition_pic/loading 24dp_0000.png" "$TMP/png/" 2>/dev/null
python3 - "$TMP/png" <<'PY'
import sys, os
try:
    from PIL import Image
except Exception as e:
    print('no Pillow:', e); sys.exit(0)
d=sys.argv[1]
for n in sorted(os.listdir(d)):
    p=os.path.join(d,n)
    try:
        im=Image.open(p)
        print(n, im.size, im.mode)
    except Exception as e:
        print(n, 'ERR', e)
PY
echo

echo "############ G. DBY vendor EGL/Vulkan/gralloc grep ############"
for f2 in "$G/vendor-transplant/raw/dby/vendor-listing-graphics.txt" "$G/vendor-transplant/raw/dby/abi-summary.txt"; do
  echo "=== $(basename "$f2") ==="
  grep -iE 'egl|gles|vulkan|gralloc|adreno|kgsl|libc\.so|libm\.so|libc\+\+' "$f2" 2>/dev/null | head -80
done
echo

echo "############ H. preinit DRM self-draw code details ############"
for f2 in "$PROJ/work/boot-image/h7/fb_screen_base.h" "$PROJ/work/boot-image/h7/fb_legacy_drm.h" "$PROJ/work/boot-image/h7/drm_legacy_section.h"; do
  [ -f "$f2" ] || continue
  echo "=== $(basename "$f2") ($(stat -c%s "$f2") B) head ==="
  head -30 "$f2"
  echo "--- functions/defines ---"
  grep -nE '^(static |void |int |i64 |long |unsigned |struct |typedef |#define )' "$f2" | head -30
done
echo
echo "--- fb_screen.h: screen/page functions ---"
grep -nE 'static (void|int|i64) (fb_|screen_|page_|splash_|draw_|render_)[a-z_]*\(' "$PROJ/work/boot-image/h7/fb_screen.h" | head -40
echo
echo "--- drm2_section.h: exposed functions ---"
grep -nE '^(static |void |int |i64 |long )' "$PROJ/work/boot-image/h7/drm2_section.h" | head -40
echo
echo "--- how preinit uses fb_screen/drm ---"
grep -n 'fb_screen_child\|fb_screen_init\|drm2_\|fb_page\|splash' "$PROJ/work/boot-image/h7/h7_preinit_v72.c" | head -40
echo

echo "############ DONE5 ############"
