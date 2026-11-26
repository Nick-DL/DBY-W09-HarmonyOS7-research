/*
 * oh_abi.h - minimal, self-contained ABI types for the HarmonyOS 7 display
 * VDI prototype (DBY-W09 port).  Layouts are copied field-for-field from the
 * OpenHarmony 6 (Samsung SM-G986N H6) public headers, which themselves match
 * the H7 vendor binaries for the fields used here (see abi/ notes).
 *
 * No libc/libc++ headers are used: this file is compiled freestanding so the
 * resulting .so can be built on any host with clang and loaded by H7's
 * composer_host / allocator_host (which provide libc and libc++ at runtime).
 *
 * License: Apache-2.0 (derived from Huawei Device Co. HDI headers).
 */
#ifndef OH_ABI_H
#define OH_ABI_H

#ifdef __cplusplus
extern "C" {
#endif

typedef __UINT8_TYPE__ uint8_t;
typedef __INT8_TYPE__ int8_t;
typedef __UINT16_TYPE__ uint16_t;
typedef __INT16_TYPE__ int16_t;
typedef __UINT32_TYPE__ uint32_t;
typedef __INT32_TYPE__ int32_t;
typedef __UINT64_TYPE__ uint64_t;
typedef __INT64_TYPE__ int64_t;
typedef __SIZE_TYPE__ size_t;
typedef __INTPTR_TYPE__ intptr_t;
typedef __UINTPTR_TYPE__ uintptr_t;

#ifdef __cplusplus
}
#endif

/* ---- buffer_handle.h (OH) ---- */
typedef struct {
    int32_t fd;
    int32_t width;
    int32_t stride;
    int32_t height;
    int32_t size;
    int32_t format;
    uint64_t usage;
    void *virAddr;
    uint64_t phyAddr;
    uint32_t reserveFds;
    uint32_t reserveInts;
    int32_t reserve[1]; /* prototype-private: GEM handle for FreeMem */
} BufferHandle;

/* ---- display/common types (OH v1_0 display_composer_type.h) ---- */
typedef struct {
    int32_t x;
    int32_t y;
    int32_t w;
    int32_t h;
} __attribute__((aligned(8))) IRect;

typedef struct {
    int32_t width;
    int32_t height;
    uint32_t freshRate;
    int32_t id;
} __attribute__((aligned(8))) DisplayModeInfo;

typedef struct {
    DisplayModeInfo v1_0;
} __attribute__((aligned(8))) DisplayModeInfoExt;

typedef struct {
    int32_t width;
    int32_t height;
    int32_t type;
    int32_t bpp;
    int32_t pixFormat;
} __attribute__((aligned(8))) LayerInfo;

typedef struct {
    uint8_t enGlobalAlpha;
    uint8_t enPixelAlpha;
    uint8_t alpha0;
    uint8_t alpha1;
    uint8_t gAlpha;
} __attribute__((aligned(8))) LayerAlpha;

typedef int32_t MaskInfo;
typedef uint32_t LayerColor;
typedef int32_t DispPowerStatus;
typedef int32_t CompositionType;
typedef int32_t BlendType;
typedef int32_t TransformType;
typedef int32_t PixelFormat;
typedef int32_t ColorGamut;

typedef struct {
    uint32_t format;
    uint32_t width;
    uint32_t height;
    uint32_t hdrCapability;
    float maxLum;
    float maxAverageLum;
    float minLum;
} HDRCapability;

/*
 * DisplayCapability mirrors the OH struct:
 *   std::string name;  -> libc++ string is 24 bytes
 *   InterfaceType type; uint32_t phyWidth, phyHeight, supportLayers,
 *   virtualDispCount; bool supportWriteBack; uint32_t propertyCount;
 *   std::vector<PropertyObject> props; -> 24 bytes
 * Offsets: name 0, type 24, phyWidth 28, phyHeight 32, supportLayers 36,
 * virtualDispCount 40, supportWriteBack 44, propertyCount 48, props 56
 * (strings/vectors are left untouched by this prototype; the caller already
 * constructed valid empty containers).
 */
typedef struct {
    uint8_t name[24];
    int32_t type;
    uint32_t phyWidth;
    uint32_t phyHeight;
    uint32_t supportLayers;
    uint32_t virtualDispCount;
    uint8_t supportWriteBack;
    uint8_t pad0[3];
    uint32_t propertyCount;
    uint8_t pad1[4];
    uint8_t props[24];
} __attribute__((aligned(8))) DisplayCapability;

/* ---- minimal C++ helpers used by the ABI (no libc++) ---- */
#ifdef __cplusplus
extern "C" {
/* libc++ global operator new/delete, resolved inside composer_host/appspawn. */
void *ABI_ZNwm(size_t) asm("_Znwm");
void ABI_ZdlPv(void *) asm("_ZdlPv");
}
/* std::vector<T> ABI: begin/end/cap pointers (libc++ layout, 24 bytes). */
struct Vec3 {
    void *begin;
    void *end;
    void *cap;
};
template <typename T>
inline void AbiVectorPush(Vec3 *v, const T &item)
{
    unsigned char *end = (unsigned char *)v->end;
    unsigned char *cap = (unsigned char *)v->cap;
    if (end == cap) {
        size_t oldN = (end - (unsigned char *)v->begin) / sizeof(T);
        size_t newN = oldN ? oldN * 2 : 4;
        T *fresh = (T *)ABI_ZNwm(newN * sizeof(T));
        for (size_t i = 0; i < oldN; i++) {
            fresh[i] = ((T *)v->begin)[i];
        }
        if (v->begin) {
            ABI_ZdlPv(v->begin);
        }
        v->begin = fresh;
        v->end = fresh + oldN;
        v->cap = fresh + newN;
        end = (unsigned char *)v->end;
    }
    *(T *)end = item;
    v->end = end + sizeof(T);
}
#endif /* __cplusplus */

#endif /* OH_ABI_H */


