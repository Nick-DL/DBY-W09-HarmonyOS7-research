/* legacy DRM uapi structs used by fb_drm_init2 */
#define DRM_IOCTL_BASE 'd'
#define DRM_IO(nr) ((unsigned long)((DRM_IOCTL_BASE << 8) | (nr)))
#define DRM_IOWR(nr, type) ((unsigned long)((3U << 30) | ((sizeof(type) & 0x3FFF) << 16) | \
                                            ((unsigned int)DRM_IOCTL_BASE << 8) | (nr)))

struct drm_mode_card_res {
    unsigned long long fb_id_ptr;
    unsigned long long crtc_id_ptr;
    unsigned long long connector_id_ptr;
    unsigned long long encoder_id_ptr;
    unsigned int count_fbs;
    unsigned int count_crtcs;
    unsigned int count_connectors;
    unsigned int count_encoders;
    unsigned int min_width, max_width, min_height, max_height;
};
struct drm_mode_modeinfo {
    unsigned int clock;
    unsigned short hdisplay, hsync_start, hsync_end, htotal, hskew;
    unsigned short vdisplay, vsync_start, vsync_end, vtotal, vscan;
    unsigned int vrefresh;
    unsigned int flags;
    unsigned int type;
    char name[32];
};
struct drm_mode_get_connector {
    unsigned long long encoders_ptr;
    unsigned long long modes_ptr;
    unsigned long long props_ptr;
    unsigned long long prop_values_ptr;
    unsigned int count_modes;
    unsigned int count_props;
    unsigned int count_encoders;
    unsigned int encoder_id;
    unsigned int connector_id;
    unsigned int connector_type;
    unsigned int connector_type_id;
    unsigned int connection;
    unsigned int mm_width;
    unsigned int mm_height;
    unsigned int subpixel;
    unsigned int pad;
};
struct drm_mode_get_encoder {
    unsigned int encoder_id;
    unsigned int encoder_type;
    unsigned int crtc_id;
    unsigned int possible_crtcs;
    unsigned int possible_clones;
};
struct drm_mode_create_dumb {
    unsigned int height;
    unsigned int width;
    unsigned int bpp;
    unsigned int flags;
    unsigned int handle;
    unsigned int pitch;
    unsigned long long size;
};
struct drm_mode_map_dumb {
    unsigned int handle;
    unsigned int pad;
    unsigned long long offset;
};
struct drm_mode_fb_cmd {
    unsigned int fb_id;
    unsigned int width;
    unsigned int height;
    unsigned int pitch;
    unsigned int bpp;
    unsigned int depth;
    unsigned int handle;
};

#define DRM_IOCTL_SET_MASTER DRM_IO(0x1e)
#define DRM_IOCTL_DROP_MASTER DRM_IO(0x1f)
#define DRM_IOCTL_MODE_GETRESOURCES DRM_IOWR(0xA0, struct drm_mode_card_res)
#define DRM_IOCTL_MODE_GETCONNECTOR DRM_IOWR(0xA7, struct drm_mode_get_connector)
#define DRM_IOCTL_MODE_GETENCODER DRM_IOWR(0xA6, struct drm_mode_get_encoder)
#define DRM_IOCTL_MODE_CREATE_DUMB DRM_IOWR(0xB2, struct drm_mode_create_dumb)
#define DRM_IOCTL_MODE_MAP_DUMB DRM_IOWR(0xB3, struct drm_mode_map_dumb)
#define DRM_IOCTL_MODE_ADDFB DRM_IOWR(0xAE, struct drm_mode_fb_cmd)

#define DRM_MODE_CONNECTED 1
#define DRM_MODE_CONNECTOR_DSI 16

static int drm2_streq(const char *a, const char *b) {
    while (*a && *b && *a == *b) { a++; b++; }
    return (*a == *b) ? 0 : 1;
}
#define str_cmp drm2_streq
