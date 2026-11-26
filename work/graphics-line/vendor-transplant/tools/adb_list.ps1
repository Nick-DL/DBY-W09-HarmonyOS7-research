$ErrorActionPreference = 'Continue'
$adb = 'D:\Program Files\platform-tools\adb.exe'
$serial = 'YOUR_DEVICE_SERIAL'
$out = 'D:\MatePad11\HarmonyOS7-DBY-W09\work\graphics-line\vendor-transplant\device-pull'
New-Item -ItemType Directory -Force -Path $out | Out-Null
New-Item -ItemType Directory -Force -Path "$out\logs" | Out-Null

function Dev($cmd) { & $adb -s $serial shell $cmd 2>&1 }

"=== props ===" | Tee-Object -FilePath "$out\logs\props.txt"
Dev 'getprop' | Tee-Object -FilePath "$out\logs\props.txt" -Append | Out-Null

"=== /vendor/lib64 count ==="
Dev 'ls /vendor/lib64 | wc -l'

"=== graphics candidates in /vendor/lib64 ==="
Dev 'ls -l /vendor/lib64 | grep -Ei "egl|gles|vulkan|gralloc|allocator|composer|mali|kgsl|adreno|gsl|display|drm|ion|dmabuf|memtrack|qdmeta|gpu"'

"=== /vendor/lib64/egl ==="
Dev 'ls -l /vendor/lib64/egl 2>/dev/null'

"=== /vendor/lib64/hw ==="
Dev 'ls -l /vendor/lib64/hw 2>/dev/null'

"=== /system/lib64 graphics (for reference) ==="
Dev 'ls -l /system/lib64 | grep -Ei "libEGL|libGLES|libvulkan|libgui|libui|libgralloc|libcomposer|liballocator|libdisplay|libdrm|libc\.so|linker"'

"=== H7-relevant OHOS props ==="
Dev 'getprop | grep -Ei "ohos|harmony|hmos|ark|graphic|opengl|vulkan|egl"'
