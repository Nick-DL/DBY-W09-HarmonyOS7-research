/*
 * drm_backend.h - DBY msm_drm backend used by both the VDI prototype .so and
 * the standalone one-frame selftest.
 */
#ifndef DBY_DRM_BACKEND_H
#define DBY_DRM_BACKEND_H

#include "oh_abi.h"

#ifdef __cplusplus
extern "C" {
#endif

/* Open /dev/dri/card0 and read the current mode/CRTC/connector. */
int dby_drm_init(const char *card_path);
void dby_drm_deinit(void);
int dby_drm_fd(void);
uint32_t dby_drm_width(void);
uint32_t dby_drm_height(void);
uint32_t dby_drm_refresh(void);
int dby_drm_wait_vblank(uint32_t *sequence, uint64_t *timestamp_ns);

/* Dumb buffer helpers (msm_drm implements the generic dumb ioctls). */
int dby_drm_alloc_dumb(uint32_t w, uint32_t h, uint32_t bpp,
                       uint32_t *handle, uint32_t *pitch, uint64_t *size);
int dby_drm_map_dumb(uint32_t handle, uint64_t size, void **addr);
int dby_drm_destroy_dumb(uint32_t handle);
int dby_drm_export_fd(uint32_t handle, int *fd_out);
int dby_drm_import_fd(int fd, uint32_t *handle_out);

/* Framebuffer + scanout. */
int dby_drm_add_fb_dumb(uint32_t handle, uint32_t w, uint32_t h, uint32_t pitch,
                        uint32_t drm_fmt, uint32_t *fb_id);
int dby_drm_add_fb_fd(int fd, uint32_t w, uint32_t h, uint32_t pitch,
                      uint32_t drm_fmt, uint32_t *fb_id);
int dby_drm_set_crtc(uint32_t fb_id);
/* Inspect split scanout capabilities without taking master or committing. */
int dby_drm_probe_split(uint32_t format);
/* Synchronously commit a full-size linear framebuffer to both DBY planes. */
int dby_drm_present_split(uint32_t fb_id, uint32_t format);
int dby_drm_remove_fb(uint32_t fb_id);
int dby_drm_set_master(void);
int dby_drm_drop_master(void);
/* Save the current CRTC/mode via GETCRTC and restore it later (best effort). */
int dby_drm_save_state(void);
int dby_drm_restore_state(void);

/* Fill a mapped ARGB/XRGB buffer with four vertical colour bars. */
void dby_drm_fill_bars(void *addr, uint32_t w, uint32_t h, uint32_t pitch);

/* One complete "first frame" test: alloc dumb -> bars -> addfb -> setcrtc.
 * Returns 0 on success; caller sleeps and tears down. */
int dby_drm_present_test_frame(int keep_seconds);

#ifdef __cplusplus
}
#endif

#endif /* DBY_DRM_BACKEND_H */
