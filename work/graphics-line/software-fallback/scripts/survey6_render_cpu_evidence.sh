#!/bin/bash
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/data/h7-graphics-survey6.txt
exec > "$OUT" 2>&1
SYS=/var/tmp/w10sys/system/lib64
echo "############ A. render_service libs: render context / cpu / raster ############"
for f in "$SYS/librender_service_base.z.so" "$SYS/librender_service.z.so" "$SYS/lib2d_graphics.z.so" "$SYS/libcomposer.z.so" "$SYS/libskia_canvaskit.z.so"; do
  echo "=== $(basename "$f") ==="
  strings -a "$f" | grep -E 'RenderContext[A-Za-z]*|GrDirectContext|MakeRaster|SkSurface::|RSCPU|CPUCanvas|Raster|software|Software|SystemGpuApiType|GpuApiType' | sort -u | head -60
done
echo

echo "############ B. libEGL: gl_to_vk / useMesa / config keys ############"
strings -a "$SYS/libEGL.so" | grep -iE 'gl_to_vk|useMesa|GL4|gl4|vulkan|zink|mesa|Mesa|isGL4|enableGL4|const\.graphic|persist\.|SystemProperties|GetParameter|GetBoolParameter' | sort -u | head -120
echo

echo "############ C. libskia_canvaskit: CPU raster capability evidence ############"
strings -a "$SYS/libskia_canvaskit.z.so" | grep -E 'MakeRaster|SkSurface_NewRaster|SkBitmap|SkCanvas|SkCodec|SkImage|SkPaint|SkFont|Raster|CPU' | sort -u | head -60
echo "--- dyn symbols (C API kits) ---"
readelf --dyn-syms -W "$SYS/libskia_canvaskit.z.so" 2>/dev/null | grep -oE ' (OH_|Skia)[A-Za-z0-9_]+' | sort -u | head -60
echo

echo "############ D. H7 composer HDI / HdiBackend requirement ############"
strings -a "$SYS/librender_service_base.z.so" | grep -iE 'HdiBackend|composer|display_composer|HdiDevice|Vsync|Hwc|hardwarecomposer' | sort -u | head -60
echo

echo "############ E. H7 bootanimation deps (quick) ############"
f=/var/tmp/w10sys/system/bin/bootanimation
readelf -d "$f" 2>/dev/null | grep NEEDED
echo

echo "############ F. H7 EGL wrapper source hints: layer init / params ############"
strings -a "$SYS/libEGL.so" | grep -E 'Layer|layer|EglWrapper|Config|config' | sort -u | head -100
echo DONE6
