## Current WKI ABI checkpoint (2026-11-22)

Native SA4606/4607 now trigger real compositor buffers. Use the verified VDI C signatures:

- CreateLayer(display, const LayerInfo*, uint32_t* layerId): THREE arguments.
- SetLayerBuffer(display, layer, const BufferHandle*, int32_t fenceFd): FOUR arguments.

The extra HDI CreateLayer argument is a cache count handled by the service; it is not VDI z-order.
Verified no-panel build: build-layer-abi-20261122 (software VSync enabled).
Full evidence: D:/MatePad11/HarmonyOS7-DBY-W09/outputs/reports/H7-WINDOW-SERVICES-COMPOSITOR-20261122.md.
Older notes below are historical.

# H7 display VDI prototype (DBY-W09)

鍙紪璇戠殑 H7 鏄剧ず composer/buffer VDI 鏇挎崲鍘熷瀷銆?*freestanding**锛堟棤 libc/libdrm渚濊禆锛夛紝
鐢?host clang 浜ゅ弶缂栬瘧 aarch64锛屼骇鐗╃洿鎺ユ浛鎹?H7 鐨勶細
- `libdisplay_composer_vdi_impl.z.so`
- `libdisplay_buffer_vdi_impl.z.so`
骞堕檮甯︿竴涓潤鎬?`dby_vdi_selftest`锛堢洿鎺ュ `/dev/dri/card0` 涓婁竴甯у洓鑹叉潯锛岀敤浜庡疄鏈哄厛楠岃瘉 DRM 璺緞锛夈€?
## 鐩綍
```
include/
  oh_abi.h              鏈€灏?ABI 绫诲瀷锛圔ufferHandle/IRect/DisplayModeInfo/DisplayCapability鈥︼紝鏃?libc 澶达級
  composer_c_abi.h      鑷姩鐢熸垚锛?1 涓?C 瀵煎嚭鍚嶏紙H6 bridge 绛惧悕 + H7 鏂板 + service dlsym 鍊欓€夛級
  drm_uapi.h            Linux DRM UAPI 缁撴瀯/ioctl锛?.19 甯冨眬锛屼笌 DBY msm_drm 鍖归厤锛?  drm_backend.h         DBY DRM 鍚庣鎺ュ彛
  syscalls.h            aarch64 鍘熷 syscall锛坥pen/ioctl/mmap/nanosleep鈥︼級
src/
  drm_backend.cpp       GETRESOURCES鈫抍onnector鈫抏ncoder鈫抍rtc锛沝umb/map/addfb/legacy SETCRTC锛汸RIME
  composer_dby.cpp      composer VDI 鐨?46 涓湡瀹炲嚱鏁帮紙棣栧抚鏈€灏忛泦锛? 鍖呭惈 stubs
  buffer_vdi_dby.cpp    IDisplayBufferVdi 瀹炵幇锛圖RM dumb + PRIME dma-buf 瀵煎嚭锛?  composer_stubs.inc    鑷姩鐢熸垚锛氬叾浣?35 涓?ABI 鍚嶅瓧杩斿洖 -5
selftest/selftest.cpp   闈欐€?aarch64 涓€甯ф祴璇曪紙5s 鑹叉潯锛?tools/
  gen_composer_abi.py   浠?H6 bridge + H7 dlsym 鍚嶅崟鐢熸垚澶?妗?  check_abi.py          绂荤嚎 ABI/ELF 楠岃瘉
build.sh                涓€閿瀯寤?+ 楠岃瘉 + 鐢熸垚 SHA256SUMS
build/                  浜х墿锛堜笉鍏ュ簱锛夛細涓や釜 .so銆乻elftest銆乤bi-verify.txt銆丼HA256SUMS.txt
```

## 鏋勫缓
```bash
bash work/graphics-vdi/prototype/build.sh
```
渚濊禆锛歨ost `clang++`锛?=14锛屾湰椤圭洰 21锛夈€乣python3`銆乣readelf/nm`銆備笉闇€瑕?OH sysroot/NDK銆?
## 褰撳墠浜х墿锛?026-11-08锛?| 鏂囦欢 | sha256 |
|---|---|
| libdisplay_composer_vdi_impl.z.so | 87131354164da3e6fc227aa83d55e34d05f275de9cdce05374197dfc81ef1c54 |
| libdisplay_buffer_vdi_impl.z.so | 16143595dc565ecbe16b7e1a6011ccea9fe675dab6c6819fa0999cd6a35d6844 |
| dby_vdi_selftest | e6335d8aa03b92d5476e86d59d809555a4e62076f47cd69e06556d567d4751bb |

ABI 妫€鏌ワ細composer 101 exported（含别名） / 81 target / 0 missing锛?4 涓?service dlsym 鍊欓€?/ 0 missing锛?涓や釜 .so SONAME 涓?H7 鍘熷巶涓€鑷达紝`DT_NEEDED=[]`銆傝瑙?`build/abi-verify.txt`銆?
## 鍘熷瀷杈圭晫
鍙疄鐜?娉ㄥ唽 + 鏌ヨ妯″紡 + 鍗曞抚涓婂睆锛堝鎴风 buffer 鎴栭缃祴璇曞浘锛?锛?鏃犵湡瀹炲悎鎴?overlay銆佹棤 fence銆乿blank 涓?Commit 鍚屾鍥炶皟銆佽儗鍏変粎瀛樺€笺€佹牸寮忓瓙闆嗐€?鍏蜂綋瑙?`../design.md` 搂6銆?
## 瀹炴満浣跨敤
瑙?`../verify.md`锛氬厛璺?selftest锛?s 鑹叉潯锛夛紝鍐嶆妸涓や釜 .so bind 鍒?H7 vendor 璺緞骞惰瀵?composer_host/allocator_host 鏃ュ織銆?
