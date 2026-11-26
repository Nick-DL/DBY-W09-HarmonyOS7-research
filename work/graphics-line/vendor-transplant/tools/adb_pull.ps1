$ErrorActionPreference = 'Continue'
$adb = 'D:\Program Files\platform-tools\adb.exe'
$serial = 'YOUR_DEVICE_SERIAL'
$root = 'D:\MatePad11\HarmonyOS7-DBY-W09\work\graphics-line\vendor-transplant'
$out = "$root\device-pull"
New-Item -ItemType Directory -Force -Path "$out\logs","$out\vendor-egl","$out\vendor-hw-graphics","$out\system-lib64","$out\vendor-lib64-graphics" | Out-Null

# full listings saved locally for offline filtering
& $adb -s $serial shell ls -l /vendor/lib64 2>&1 | Out-File "$out\logs\vendor-lib64-ls.txt" -Encoding utf8
& $adb -s $serial shell ls -l /system/lib64 2>&1 | Out-File "$out\logs\system-lib64-ls.txt" -Encoding utf8
& $adb -s $serial shell getprop 2>&1 | Out-File "$out\logs\props.txt" -Encoding utf8

# EGL implementation dir (small)
& $adb -s $serial pull /vendor/lib64/egl "$out\vendor-egl" 2>&1 | Out-Null

# selected vendor graphics libs
$vendorFiles = @(
  '/vendor/lib64/vulkan.adreno.so',
  '/vendor/lib64/libgsl.so',
  '/vendor/lib64/libadreno_utils.so',
  '/vendor/lib64/libllvm-glnext.so',
  '/vendor/lib64/libllvm-qgl.so',
  '/vendor/lib64/libgpudataproducer.so',
  '/vendor/lib64/libmemutils.so',
  '/vendor/lib64/libgralloccore.so',
  '/vendor/lib64/libgrallocutils.so',
  '/vendor/lib64/libgralloc_priv.so',
  '/vendor/lib64/libqdMetaData.so',
  '/vendor/lib64/libdisplayconfig.so',
  '/vendor/lib64/libdisplaydebug.so',
  '/vendor/lib64/libdrm.so',
  '/vendor/lib64/libdmabufheap.so',
  '/vendor/lib64/libion.so',
  '/vendor/lib64/libsync.so',
  '/vendor/lib64/libcutils.so',
  '/vendor/lib64/libvndksupport.so',
  '/vendor/lib64/libbase.so',
  '/vendor/lib64/libutils.so',
  '/vendor/lib64/libhidlbase.so',
  '/vendor/lib64/libnativewindow.so',
  '/vendor/lib64/libgralloccore.so',
  '/vendor/lib64/libhwdisplay.so',
  '/vendor/lib64/libdisplayengine.so'
)
foreach ($f in $vendorFiles) { & $adb -s $serial pull $f "$out\vendor-lib64-graphics\" 2>&1 | Out-Null }

# selected hw HAL modules
$hwFiles = @(
  '/vendor/lib64/hw/gralloc.kona.so',
  '/vendor/lib64/hw/gralloc.default.so',
  '/vendor/lib64/hw/android.hardware.graphics.mapper@3.0-impl-qti-display.so',
  '/vendor/lib64/hw/android.hardware.graphics.mapper@4.0-impl-qti-display.so',
  '/vendor/lib64/hw/android.hardware.memtrack@1.0-impl.so',
  '/vendor/lib64/hw/memtrack.kona.so',
  '/vendor/lib64/hw/vulkan.adreno.so',
  '/vendor/lib64/hw/libhwdisplay.default.so',
  '/vendor/lib64/hw/vendor.huawei.hardware.hwdisplay@1.1-impl.so',
  '/vendor/lib64/hw/vendor.huawei.hardware.hwdisplay.displayengine@1.2-impl.so',
  '/vendor/lib64/hw/vendor.huawei.hardware.hwdisplay.displayengine.algorithmproxy@1.0-impl.so'
)
foreach ($f in $hwFiles) { & $adb -s $serial pull $f "$out\vendor-hw-graphics\" 2>&1 | Out-Null }

# system bionic base + Android graphics framework refs (read via shell, no root needed)
$sysFiles = @(
  '/system/lib64/libEGL.so',
  '/system/lib64/libGLESv2.so',
  '/system/lib64/libGLESv1_CM.so',
  '/system/lib64/libGLESv3.so',
  '/system/lib64/libvulkan.so',
  '/system/lib64/libgui.so',
  '/system/lib64/libui.so',
  '/system/lib64/libnativewindow.so',
  '/system/lib64/libgralloccore.so',
  '/system/lib64/libgrallocutils.so',
  '/system/lib64/libc.so',
  '/system/lib64/libm.so',
  '/system/lib64/libdl.so',
  '/system/lib64/liblog.so',
  '/system/lib64/libcutils.so',
  '/system/lib64/libsync.so',
  '/system/lib64/libion.so',
  '/system/lib64/libhardware.so',
  '/system/lib64/libhidlbase.so',
  '/system/lib64/libhwbinder.so',
  '/system/lib64/libbinder.so',
  '/system/lib64/libdisplayconfig.so',
  '/system/lib64/libqdMetaData.so',
  '/system/lib64/libdmabufheap.so',
  '/system/lib64/libarect.so',
  '/system/bin/linker64',
  '/system/bin/hw/android.hardware.graphics.composer@2.4-service',
  '/vendor/bin/hw/android.hardware.graphics.composer@2.4-service',
  '/vendor/bin/hw/android.hardware.graphics.allocator@4.0-service'
)
foreach ($f in $sysFiles) {
  $dst = "$out\system-lib64\" + ($f -replace '^/system/(lib64|bin)/', '' -replace '/', '_')
  & $adb -s $serial pull $f $dst 2>&1 | Out-Null
}

Write-Host "=== pulled files ==="
Get-ChildItem -Recurse -File "$out" | Select-Object @{n='rel';e={$_.FullName.Substring($out.Length+1)}},Length | Format-Table -AutoSize
