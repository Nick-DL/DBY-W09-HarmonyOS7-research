/* Auto-generated (v3): H7 composer VDI C-ABI prototype (DBY). Apache-2.0. */
#ifndef COMPOSER_C_ABI_H
#define COMPOSER_C_ABI_H
#include "oh_abi.h"

#ifdef __cplusplus
extern "C" {
#endif

int32_t ClearDisplayClientBuffer();
int32_t ClearLayerBuffer();
int32_t Commit(uint32_t p0, int32_t* p1);
int32_t CommitTunnelLayer();
int32_t CreateLayer(uint32_t p0, const LayerInfo* p1, uint32_t p2, uint32_t* p3);
int32_t CreateVirtualDisplay(uint32_t p0, uint32_t p1, int32_t* p2, uint32_t* p3);
int32_t DeinitDisplay();
int32_t DestroyLayer(uint32_t p0, uint32_t p1);
int32_t DestroyVirtualDisplay(uint32_t p0);
int32_t EnableHardwareCursorStats();
int32_t FastPresent();
int32_t GetDisplayBacklight(uint32_t p0, uint32_t* p1);
int32_t GetDisplayCapability(uint32_t p0, DisplayCapability* p1);
int32_t GetDisplayClientTargetProperty();
int32_t GetDisplayCompChange(uint32_t p0, void* p1, void* p2);
int32_t GetDisplayConnectionType();
int32_t GetDisplayIdentificationData();
int32_t GetDisplayMode(uint32_t p0, uint32_t* p1);
int32_t GetDisplayPowerStatus(uint32_t p0, DispPowerStatus* p1);
int32_t GetDisplayProperty(uint32_t p0, uint32_t p1, uint64_t* p2);
int32_t GetDisplayReleaseFence(uint32_t p0, void* p1, void* p2);
int32_t GetDisplaySupportedColorGamuts(uint32_t p0, void* p1);
int32_t GetDisplaySupportedModes(uint32_t p0, void* p1);
int32_t GetDisplaySupportedModesExt(uint32_t p0, void* p1);
int32_t GetDisplayVBlankPeriod(uint32_t p0, uint64_t* p1);
int32_t GetDisplayVCPFeature();
int32_t GetDumpInfo();
int32_t GetHDRCapabilityInfos(uint32_t p0, HDRCapability* p1);
int32_t GetHardwareCursorStats();
int32_t GetLayerColor();
int32_t GetPanelPowerStatus();
int32_t GetSupportLayerType();
int32_t GetSupportedLayerPerFrameParameterKey(void* p0);
int32_t InitDisplay();
int32_t PrepareDisplayLayers(uint32_t p0, bool* p1);
int32_t RegDisplayVBlankCallback(uint32_t p0, void* p1, void* p2);
int32_t RegDisplayVBlankIdleCallback(void* p0, void* p1);
int32_t RegHotPlugCallback(void* p0, void* p1);
int32_t RegHwcEventCallback(void* p0, void* p1);
int32_t RegRefreshCallback(void* p0, void* p1);
int32_t RegSeamlessChangeCallback(void* p0, void* p1);
int32_t SetClientBufferCacheCount();
int32_t SetDisplayActiveRegion();
int32_t SetDisplayBacklight(uint32_t p0, uint32_t p1);
int32_t SetDisplayClientBuffer(uint32_t p0, const BufferHandle* p1, int32_t p2);
int32_t SetDisplayClientCrop(uint32_t p0, const IRect* p1);
int32_t SetDisplayClientDamage(uint32_t p0, void* p1);
int32_t SetDisplayColorGamut();
int32_t SetDisplayConstraint(uint32_t p0, uint64_t p1, uint64_t p2, uint32_t p3);
int32_t SetDisplayMode(uint32_t p0, uint32_t p1);
int32_t SetDisplayModeAsync(uint32_t p0, uint32_t p1, void* p2, void* p3);
int32_t SetDisplayOverlayResolution(uint32_t p0, uint32_t p1, uint32_t p2);
int32_t SetDisplayPerFrameParameter();
int32_t SetDisplayPowerStatus(uint32_t p0, DispPowerStatus p1);
int32_t SetDisplayProperty(uint32_t p0, uint32_t p1, uint64_t p2);
int32_t SetDisplayVCPFeature();
int32_t SetDisplayVsyncEnabled(uint32_t p0, bool p1);
int32_t SetLayerAlpha(uint32_t p0, uint32_t p1, const LayerAlpha* p2);
int32_t SetLayerBlendType(uint32_t p0, uint32_t p1, BlendType p2);
int32_t SetLayerBuffer(uint32_t p0, uint32_t p1, const BufferHandle* p2, uint32_t p3, int32_t p4, void* p5);
int32_t SetLayerColor(uint32_t p0, uint32_t p1, const LayerColor* p2);
int32_t SetLayerCompositionType(uint32_t p0, uint32_t p1, CompositionType p2);
int32_t SetLayerCrop(uint32_t p0, uint32_t p1, const IRect* p2);
int32_t SetLayerDirtyRegion(uint32_t p0, uint32_t p1, void* p2);
int32_t SetLayerMaskInfo(uint32_t p0, uint32_t p1, const MaskInfo p2);
int32_t SetLayerPerFrameParameter(uint32_t p0, uint32_t p1, void* p2, void* p3);
int32_t SetLayerPreMulti(uint32_t p0, uint32_t p1, bool p2);
int32_t SetLayerRegion(uint32_t p0, uint32_t p1, const IRect* p2);
int32_t SetLayerTransformMode(uint32_t p0, uint32_t p1, TransformType p2);
int32_t SetLayerVisibleRegion(uint32_t p0, uint32_t p1, void* p2);
int32_t SetLayerZorder(uint32_t p0, uint32_t p1, uint32_t p2);
int32_t SetTunnelLayerBuffer();
int32_t SetTunnelLayerId();
int32_t SetTunnelLayerPosition();
int32_t SetTunnelLayerProperty();
int32_t SetVirtualDisplayBuffer(uint32_t p0, const BufferHandle* p1, const int32_t p2);
int32_t UpdateConfig();
int32_t UpdateHardwareCursor();
int32_t VdiClearResources();
int32_t VdiReadBack();
int32_t memcpy_s();

#ifdef __cplusplus
}
#endif
#endif
