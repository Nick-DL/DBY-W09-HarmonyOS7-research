/*
 * drm_uapi.h - minimal Linux DRM UAPI definitions for the DBY prototype.
 * Field order/sizes match Linux 4.19 DRM UAPI (used by DBY's msm_drm driver);
 * ioctl numbers are built with the standard _IOC encoding.
 * License: Apache-2.0 (definitions from Linux UAPI, GPL-2.0 WITH Linux-syscall-note).
 */
#ifndef DBY_DRM_UAPI_H
#define DBY_DRM_UAPI_H

#include "oh_abi.h"

#define DBY_DRM_MAX_NAME 32
#define DBY_DRM_MAX_PLANES 4
#define DBY_DRM_PLANE_TYPE_OVERLAY 0
#define DBY_DRM_PLANE_TYPE_PRIMARY 1
#define DBY_DRM_PLANE_TYPE_CURSOR 2
#define DBY_DRM_MODE_CONNECTED 1
#define DBY_DRM_MODE_ATOMIC_TEST_ONLY 0x0100
#define DBY_DRM_MODE_OBJECT_PLANE 0xeeeeeeeeU
#define DBY_DRM_MODE_PROP_IMMUTABLE (1U << 2)
#define DBY_DRM_CLIENT_CAP_ATOMIC 3

struct dby_drm_modeinfo {
    uint32_t clock;
    uint16_t hdisplay;
    uint16_t hsync_start;
    uint16_t hsync_end;
    uint16_t htotal;
    uint16_t hskew;
    uint16_t vdisplay;
    uint16_t vsync_start;
    uint16_t vsync_end;
    uint16_t vtotal;
    uint16_t vscan;
    uint32_t vrefresh;
    uint32_t flags;
    uint32_t type;
    char name[DBY_DRM_MAX_NAME];
};

static_assert(sizeof(dby_drm_modeinfo) == 68, "DRM modeinfo size");
static_assert(__builtin_offsetof(dby_drm_modeinfo, name) == 36, "DRM modeinfo name offset");

struct dby_drm_mode_card_res {
    uint64_t fb_id_ptr;
    uint64_t crtc_id_ptr;
    uint64_t connector_id_ptr;
    uint64_t encoder_id_ptr;
    uint32_t count_fbs;
    uint32_t count_crtcs;
    uint32_t count_connectors;
    uint32_t count_encoders;
    uint32_t min_width;
    uint32_t max_width;
    uint32_t min_height;
    uint32_t max_height;
};

struct dby_drm_mode_get_connector {
    uint64_t encoders_ptr;
    uint64_t modes_ptr;
    uint64_t props_ptr;
    uint64_t prop_values_ptr;
    uint32_t count_modes;
    uint32_t count_props;
    uint32_t count_encoders;
    uint32_t encoder_id;
    uint32_t connector_id;
    uint32_t connector_type;
    uint32_t connector_type_id;
    uint32_t connection;
    uint32_t mm_width;
    uint32_t mm_height;
    uint32_t subpixel;
    uint32_t pad;
};

struct dby_drm_mode_get_encoder {
    uint32_t encoder_id;
    uint32_t encoder_type;
    uint32_t crtc_id;
    uint32_t possible_crtcs;
    uint32_t possible_clones;
};

struct dby_drm_mode_crtc {
    uint64_t set_connectors_ptr;
    uint32_t count_connectors;
    uint32_t crtc_id;
    uint32_t fb_id;
    uint32_t x;
    uint32_t y;
    uint32_t gamma_size;
    uint32_t mode_valid;
    struct dby_drm_modeinfo mode;
};

struct dby_drm_mode_create_dumb {
    uint32_t height;
    uint32_t width;
    uint32_t bpp;
    uint32_t flags;
    uint32_t handle;
    uint32_t pitch;
    uint64_t size;
};

struct dby_drm_mode_map_dumb {
    uint32_t handle;
    uint32_t pad;
    uint64_t offset;
};

struct dby_drm_mode_destroy_dumb {
    uint32_t handle;
};

struct dby_drm_mode_fb_cmd2 {
    uint32_t fb_id;
    uint32_t width;
    uint32_t height;
    uint32_t pixel_format;
    uint32_t flags;
    uint32_t handles[DBY_DRM_MAX_PLANES];
    uint32_t pitches[DBY_DRM_MAX_PLANES];
    uint32_t offsets[DBY_DRM_MAX_PLANES];
    uint64_t modifier[DBY_DRM_MAX_PLANES];
};

struct dby_drm_prime_handle {
    uint32_t handle;
    uint32_t flags;
    int32_t fd;
};

struct dby_drm_set_client_cap {
    uint64_t capability;
    uint64_t value;
};

struct dby_drm_mode_get_plane_res {
    uint64_t plane_id_ptr;
    uint32_t count_planes;
    uint32_t pad;
};

struct dby_drm_mode_get_plane {
    uint32_t plane_id;
    uint32_t crtc_id;
    uint32_t fb_id;
    uint32_t possible_crtcs;
    uint32_t gamma_size;
    uint32_t count_format_types;
    uint64_t format_type_ptr;
};

struct dby_drm_mode_object_properties {
    uint64_t props_ptr;
    uint64_t prop_values_ptr;
    uint32_t count_props;
    uint32_t obj_id;
    uint32_t obj_type;
    uint32_t pad;
};

struct dby_drm_mode_get_property {
    uint64_t values_ptr;
    uint64_t enum_blob_ptr;
    uint32_t prop_id;
    uint32_t flags;
    char name[32];
    uint32_t count_values;
    uint32_t count_enum_blobs;
};

struct dby_drm_mode_atomic {
    uint32_t flags;
    uint32_t count_objs;
    uint64_t objs_ptr;
    uint64_t count_props_ptr;
    uint64_t props_ptr;
    uint64_t prop_values_ptr;
    uint64_t reserved;
    uint64_t user_data;
};

static_assert(sizeof(dby_drm_mode_get_plane_res) == 16, "DRM GETPLANERESOURCES size");
static_assert(sizeof(dby_drm_mode_get_plane) == 32, "DRM GETPLANE size");
static_assert(sizeof(dby_drm_mode_object_properties) == 32, "DRM OBJ_GETPROPERTIES size");
static_assert(sizeof(dby_drm_mode_get_property) == 64, "DRM GETPROPERTY size");
static_assert(sizeof(dby_drm_mode_atomic) == 56, "DRM atomic request size");

#define DBY_DRM_IOCTL_BASE ((unsigned long)((3U << 30) | (('d') << 8)))
#define DBY_DRM_IOWR(nr, type) \
    ((unsigned long)(DBY_DRM_IOCTL_BASE | ((unsigned long)(sizeof(type) & 0x3FFF) << 16) | (nr)))
#define DBY_DRM_IOW(nr, type) DBY_DRM_IOWR(nr, type)

#define DBY_DRM_IOCTL_SET_CLIENT_CAP ((1UL << 30) | (sizeof(struct dby_drm_set_client_cap) << 16) | ('d' << 8) | 0x0d)
#define DBY_DRM_IOCTL_SET_MASTER (('d' << 8) | 0x1e)
#define DBY_DRM_IOCTL_DROP_MASTER (('d' << 8) | 0x1f)
#define DBY_DRM_IOCTL_MODE_GETPROPERTY DBY_DRM_IOWR(0xAA, struct dby_drm_mode_get_property)
#define DBY_DRM_IOCTL_MODE_GETPLANERESOURCES DBY_DRM_IOWR(0xB5, struct dby_drm_mode_get_plane_res)
#define DBY_DRM_IOCTL_MODE_GETPLANE DBY_DRM_IOWR(0xB6, struct dby_drm_mode_get_plane)
#define DBY_DRM_IOCTL_MODE_OBJ_GETPROPERTIES DBY_DRM_IOWR(0xB9, struct dby_drm_mode_object_properties)
#define DBY_DRM_IOCTL_MODE_ATOMIC DBY_DRM_IOWR(0xBC, struct dby_drm_mode_atomic)
#define DBY_DRM_IOCTL_MODE_GETRESOURCES DBY_DRM_IOWR(0xA0, struct dby_drm_mode_card_res)
#define DBY_DRM_IOCTL_MODE_SETCRTC DBY_DRM_IOWR(0xA2, struct dby_drm_mode_crtc)
#define DBY_DRM_IOCTL_MODE_GETCONNECTOR DBY_DRM_IOWR(0xA7, struct dby_drm_mode_get_connector)
#define DBY_DRM_IOCTL_MODE_GETENCODER DBY_DRM_IOWR(0xA6, struct dby_drm_mode_get_encoder)
#define DBY_DRM_IOCTL_MODE_GETCRTC DBY_DRM_IOWR(0xA1, struct dby_drm_mode_crtc)
#define DBY_DRM_IOCTL_MODE_ADDFB2 DBY_DRM_IOWR(0xB8, struct dby_drm_mode_fb_cmd2)
#define DBY_DRM_IOCTL_MODE_CREATE_DUMB DBY_DRM_IOWR(0xB2, struct dby_drm_mode_create_dumb)
#define DBY_DRM_IOCTL_MODE_MAP_DUMB DBY_DRM_IOWR(0xB3, struct dby_drm_mode_map_dumb)
#define DBY_DRM_IOCTL_MODE_DESTROY_DUMB DBY_DRM_IOWR(0xB4, struct dby_drm_mode_destroy_dumb)
#define DBY_DRM_IOCTL_PRIME_HANDLE_TO_FD DBY_DRM_IOWR(0x2D, struct dby_drm_prime_handle)
#define DBY_DRM_IOCTL_PRIME_FD_TO_HANDLE DBY_DRM_IOWR(0x2E, struct dby_drm_prime_handle)

/* fourcc codes used by OH PixelFormat mapping (DRM_FORMAT_*) */
#define DBY_DRM_FORMAT_XRGB8888 0x34325258u /* 'XR24' */
#define DBY_DRM_FORMAT_ARGB8888 0x34325241u /* 'AR24' */
#define DBY_DRM_FORMAT_XBGR8888 0x34324258u /* 'XB24' */
#define DBY_DRM_FORMAT_ABGR8888 0x34324241u /* 'AB24' */
#define DBY_DRM_FORMAT_RGB888 0x34324752u   /* 'RG24' */
#define DBY_DRM_FORMAT_BGR888 0x34324742u   /* 'BG24' */
#define DBY_DRM_FORMAT_RGB565 0x36314752u   /* 'RG16' */
#define DBY_DRM_FORMAT_NV12 0x3231564eu     /* 'NV12' */

/* OH BufferHandle pixel formats (subset; H7 v1_0 display_composer_type) */
#define DBY_PIXEL_FMT_RGBA_8888 12
#define DBY_PIXEL_FMT_RGBX_8888 13
#define DBY_PIXEL_FMT_BGRA_8888 16
#define DBY_PIXEL_FMT_BGRX_8888 17
#define DBY_PIXEL_FMT_RGB_888 18
#define DBY_PIXEL_FMT_RGB_565 20
#define DBY_PIXEL_FMT_YUV_422_I 14

static inline uint32_t dby_oh_format_to_drm(int32_t fmt)
{
    switch (fmt) {
        case DBY_PIXEL_FMT_RGBA_8888:
            return DBY_DRM_FORMAT_ABGR8888;
        case DBY_PIXEL_FMT_RGBX_8888:
            return DBY_DRM_FORMAT_XBGR8888;
        case DBY_PIXEL_FMT_BGRA_8888:
            return DBY_DRM_FORMAT_ARGB8888;
        case DBY_PIXEL_FMT_BGRX_8888:
            return DBY_DRM_FORMAT_XRGB8888;
        case DBY_PIXEL_FMT_RGB_888:
            return DBY_DRM_FORMAT_BGR888;
        case DBY_PIXEL_FMT_RGB_565:
            return DBY_DRM_FORMAT_RGB565;
        default:
            return DBY_DRM_FORMAT_XRGB8888;
    }
}

#endif /* DBY_DRM_UAPI_H */
