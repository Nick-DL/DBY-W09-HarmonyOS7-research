/*
 * legacy plane path: SETCRTC (works, no properties needed) + SETPLANE for the
 * two 800px halves, exactly like Android's composer layout.
 */
struct drm_mode_crtc {
    unsigned long long set_connectors_ptr;
    unsigned int count_connectors;
    unsigned int crtc_id;
    unsigned int fb_id;
    unsigned int x, y;
    unsigned int gamma_size;
    unsigned int mode_valid;
    struct drm_mode_modeinfo mode;
};
struct drm_mode_set_plane {
    unsigned int plane_id;
    unsigned int crtc_id;
    unsigned int fb_id;
    unsigned int flags;
    int crtc_x, crtc_y;
    unsigned int crtc_w, crtc_h;
    unsigned int src_x, src_y;
    unsigned int src_h, src_w;
};
#define DRM_IOCTL_MODE_SETCRTC ((unsigned long)((3U << 30) | ((sizeof(struct drm_mode_crtc) & 0x3FFF) << 16) | (('d') << 8) | 0xA2))
#define DRM_IOCTL_MODE_SETPLANE ((unsigned long)((3U << 30) | ((sizeof(struct drm_mode_set_plane) & 0x3FFF) << 16) | (('d') << 8) | 0xB7))

static int fb_drm_legacy_setcrtc(struct fb_drm_state2 *st, struct drm_mode_modeinfo *mode, unsigned int fb) {
    struct drm_mode_crtc c;
    for (i64 i = 0; i < (i64)sizeof(c); i++) ((char *)&c)[i] = 0;
    c.crtc_id = st->crtc_id;
    c.fb_id = fb;
    c.set_connectors_ptr = (unsigned long long)(i64)&st->conn_id;
    c.count_connectors = 1;
    c.mode_valid = 1;
    {
        char *dst = (char *)&c.mode;
        char *srcm = (char *)mode;
        for (i64 k = 0; k < (i64)sizeof(c.mode); k++) dst[k] = srcm[k];
    }
    i64 r = drm2_ioctl(st->fd, DRM_IOCTL_MODE_SETCRTC, &c);
    mlog("drm2 legacy setcrtc", r);
    return r == 0 ? 0 : -1;
}

static int fb_drm_legacy_setplane(struct fb_drm_state2 *st, unsigned int plane,
                                  unsigned int fb, int half) {
    struct drm_mode_set_plane p;
    for (i64 i = 0; i < (i64)sizeof(p); i++) ((char *)&p)[i] = 0;
    p.plane_id = plane;
    p.crtc_id = st->crtc_id;
    p.fb_id = fb;
    p.crtc_x = half ? 800 : 0;
    p.crtc_y = 0;
    p.crtc_w = 800;
    p.crtc_h = 2560;
    p.src_x = (half ? 800 : 0) << 16;
    p.src_y = 0;
    p.src_w = 800 << 16;
    p.src_h = 2560 << 16;
    return (int)drm2_ioctl(st->fd, DRM_IOCTL_MODE_SETPLANE, &p);
}

static int fb_drm_legacy_setup(struct fb_drm_state2 *st, unsigned int fb) {
    if (fb_drm_legacy_setcrtc(st, &st->mode, fb) != 0) return -1;
    /* enumerate overlay/primary candidates (GETPLANE works without properties) */
    unsigned int ids[64];
    struct drm_mode_get_plane_res pr;
    for (i64 i = 0; i < (i64)sizeof(pr); i++) ((char *)&pr)[i] = 0;
    pr.plane_id_ptr = (unsigned long long)(i64)ids;
    pr.count_planes = 64;
    if (drm2_ioctl(st->fd, DRM_IOCTL_MODE_GETPLANERESOURCES, &pr) != 0) return -1;
    int total = (int)pr.count_planes;
    if (total > 64) total = 64;
    unsigned int cand[16];
    int ncand = 0;
    for (int i = 0; i < total && ncand < 16; i++) {
        struct drm_mode_get_plane g;
        for (i64 k = 0; k < (i64)sizeof(g); k++) ((char *)&g)[k] = 0;
        g.plane_id = ids[i];
        if (drm2_ioctl(st->fd, DRM_IOCTL_MODE_GETPLANE, &g) != 0) continue;
        /* possible_crtcs bitmask refers to the crtc list order; accept if any bit set */
        if (!g.possible_crtcs) continue;
        cand[ncand++] = ids[i];
    }
    mlog("drm2 legacy cand", ncand);
    for (int a = 0; a < ncand; a++) {
        int ra = fb_drm_legacy_setplane(st, cand[a], fb, 0);
        mlog("drm2 lp a ret", ra);
        if (ra != 0) continue;
        for (int b = 0; b < ncand; b++) {
            if (b == a) continue;
            int rb = fb_drm_legacy_setplane(st, cand[b], fb, 1);
            mlog("drm2 lp b ret", rb);
            if (rb == 0) {
                st->plane_a = cand[a];
                st->plane_b = cand[b];
                mlog("drm2 legacy plane_a", (i64)cand[a]);
                mlog("drm2 legacy plane_b", (i64)cand[b]);
                return 0;
            }
        }
    }
    mlog("drm2 legacy no pair", 0);
    return -1;
}
