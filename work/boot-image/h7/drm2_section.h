/*
 * drm2_section.h - replacement DRM section for fb_screen.h implementing the
 * Android-style two-plane layout (left/right 800px halves of one 1600x2560
 * framebuffer, one plane per DSI mixer) through atomic commits.
 */
#define DRM_IOCTL_MODE_GETPROPERTY ((unsigned long)((3U << 30) | ((sizeof(struct drm_mode_get_property) & 0x3FFF) << 16) | (('d') << 8) | 0xAA))
#define DRM_IOCTL_MODE_GETPLANERESOURCES ((unsigned long)((3U << 30) | ((sizeof(struct drm_mode_get_plane_res) & 0x3FFF) << 16) | (('d') << 8) | 0xB5))
#define DRM_IOCTL_MODE_GETPLANE ((unsigned long)((3U << 30) | ((sizeof(struct drm_mode_get_plane) & 0x3FFF) << 16) | (('d') << 8) | 0xB6))
#define DRM_IOCTL_MODE_OBJ_GETPROPERTIES ((unsigned long)((3U << 30) | ((sizeof(struct drm_mode_obj_get_properties) & 0x3FFF) << 16) | (('d') << 8) | 0xB9))
#define DRM_IOCTL_MODE_ATOMIC ((unsigned long)((3U << 30) | ((sizeof(struct drm_mode_atomic) & 0x3FFF) << 16) | (('d') << 8) | 0xBC))
#define DRM_IOCTL_MODE_CREATEPROPBLOB ((unsigned long)((3U << 30) | ((sizeof(struct drm_mode_create_blob) & 0x3FFF) << 16) | (('d') << 8) | 0xBD))

#define DRM_MODE_OBJECT_CRTC 0xcccccccc
#define DRM_MODE_OBJECT_CONNECTOR 0xc0c0c0c0
#define DRM_MODE_OBJECT_PLANE 0xeeeeeeee

#define DRM_PLANE_TYPE_PRIMARY 1
#define DRM_PLANE_TYPE_OVERLAY 0

#define DRM_MODE_ATOMIC_ALLOW_MODESET 0x1

struct drm_mode_get_property {
    unsigned long long values_ptr;
    unsigned long long enum_blob_ptr;
    unsigned int prop_id;
    unsigned int flags;
    char name[32];
    unsigned int count_values;
    unsigned int count_enum_blobs;
};
struct drm_mode_get_plane_res {
    unsigned long long plane_id_ptr;
    unsigned int count_planes;
    unsigned int pad;
};
struct drm_mode_get_plane {
    unsigned int plane_id;
    unsigned int crtc_id;
    unsigned int fb_id;
    unsigned int possible_crtcs;
    unsigned int gamma_size;
    unsigned int count_format_types;
    unsigned long long format_type_ptr;
};
struct drm_mode_obj_get_properties {
    unsigned long long props_ptr;
    unsigned long long prop_values_ptr;
    unsigned int count_props;
    unsigned int obj_id;
    unsigned int obj_type;
    unsigned int pad;
};
struct drm_mode_create_blob {
    unsigned long long data;
    unsigned int length;
    unsigned int blob_id;
};
struct drm_mode_atomic {
    unsigned int flags;
    unsigned int count_objs;
    unsigned long long objs_ptr;
    unsigned long long count_props_ptr;
    unsigned long long props_ptr;
    unsigned long long prop_values_ptr;
    unsigned long long reserved;
    unsigned long long user_data;
};

#define DRM_ATOMIC_MAX_PROPS 40
struct drm_atomic_req {
    unsigned int objs[8];
    unsigned int nobjs;
    unsigned int props[DRM_ATOMIC_MAX_PROPS];
    unsigned long long vals[DRM_ATOMIC_MAX_PROPS];
    unsigned int count_props[8];
    unsigned int nprops;
};

struct drm_plane_info {
    unsigned int id;
    unsigned int type;
    unsigned int zpos_id;
    unsigned int fb_id_id;
    unsigned int crtc_id_id;
    unsigned int src_x_id, src_y_id, src_w_id, src_h_id;
    unsigned int crtc_x_id, crtc_y_id, crtc_w_id, crtc_h_id;
    int valid;
};

struct fb_drm_state2 {
    int fd;
    unsigned int crtc_id;
    unsigned int conn_id;
    struct drm_mode_modeinfo mode;
    unsigned int blob_id;
    unsigned int crtc_prop_active, crtc_prop_mode;
    unsigned int conn_prop_crtc;
    struct drm_plane_info planes[8];
    int nplanes;
    int plane_a, plane_b;      /* indexes into planes[] */
    unsigned int fb_id[2];
    unsigned int handle[2];
    char *mem[2];
    i64 size[2];
    int cur;
    int next;
};

static i64 drm2_ioctl(int fd, unsigned long req, void *arg) {
    return sys4(SYS_ioctl, fd, (i64)req, (i64)arg, 0);
}

static unsigned long long drm2_get_prop_value(int fd, unsigned int obj_id,
                                              unsigned int obj_type,
                                              const char *name, unsigned int *prop_id_out) {
    unsigned int props[80];
    unsigned long long vals[80];
    struct drm_mode_obj_get_properties gp;
    for (i64 i = 0; i < (i64)sizeof(gp); i++) ((char *)&gp)[i] = 0;
    gp.props_ptr = (unsigned long long)(i64)props;
    gp.prop_values_ptr = (unsigned long long)(i64)vals;
    gp.count_props = 80;
    gp.obj_id = obj_id;
    gp.obj_type = obj_type;
    if (drm2_ioctl(fd, DRM_IOCTL_MODE_OBJ_GETPROPERTIES, &gp) != 0) return (unsigned long long)-1;
    int n = (int)gp.count_props;
    if (n > 80) n = 80;
    for (int i = 0; i < n; i++) {
        struct drm_mode_get_property pr;
        for (i64 k = 0; k < (i64)sizeof(pr); k++) ((char *)&pr)[k] = 0;
        pr.prop_id = props[i];
        if (drm2_ioctl(fd, DRM_IOCTL_MODE_GETPROPERTY, &pr) != 0) continue;
        if (str_cmp(pr.name, name) == 0) {
            if (prop_id_out) *prop_id_out = pr.prop_id;
            return vals[i];
        }
    }
    return (unsigned long long)-1;
}

static unsigned int drm2_find_prop(int fd, unsigned int obj_id, unsigned int obj_type, const char *name) {
    unsigned int pid = 0;
    unsigned long long v = drm2_get_prop_value(fd, obj_id, obj_type, name, &pid);
    if (v == (unsigned long long)-1) return 0;
    return pid;
}

static void drm2_req_init(struct drm_atomic_req *r) {
    for (i64 i = 0; i < (i64)sizeof(*r); i++) ((char *)r)[i] = 0;
}
static void drm2_req_obj(struct drm_atomic_req *r, unsigned int obj) {
    r->objs[r->nobjs] = obj;
    r->count_props[r->nobjs] = 0;
    r->nobjs++;
}
static void drm2_req_prop(struct drm_atomic_req *r, unsigned int prop, unsigned long long val) {
    r->props[r->nprops] = prop;
    r->vals[r->nprops] = val;
    r->nprops++;
    r->count_props[r->nobjs - 1]++;
}

static int drm2_commit(int fd, struct drm_atomic_req *r, unsigned int flags) {
    struct drm_mode_atomic a;
    for (i64 i = 0; i < (i64)sizeof(a); i++) ((char *)&a)[i] = 0;
    a.flags = flags;
    a.count_objs = r->nobjs;
    a.objs_ptr = (unsigned long long)(i64)r->objs;
    a.count_props_ptr = (unsigned long long)(i64)r->count_props;
    a.props_ptr = (unsigned long long)(i64)r->props;
    a.prop_values_ptr = (unsigned long long)(i64)r->vals;
    return (int)drm2_ioctl(fd, DRM_IOCTL_MODE_ATOMIC, &a);
}

/* enumerate candidate planes for our crtc */
static int drm2_enum_planes(struct fb_drm_state2 *st, int ncrtc, unsigned int *crtcs, int crtc_idx) {
    unsigned int ids[64];
    struct drm_mode_get_plane_res pr;
    for (i64 i = 0; i < (i64)sizeof(pr); i++) ((char *)&pr)[i] = 0;
    pr.plane_id_ptr = (unsigned long long)(i64)ids;
    pr.count_planes = 64;
    if (drm2_ioctl(st->fd, DRM_IOCTL_MODE_GETPLANERESOURCES, &pr) != 0) return -1;
    int total = (int)pr.count_planes;
    if (total > 64) total = 64;
    st->nplanes = 0;
    for (int i = 0; i < total; i++) {
        struct drm_mode_get_plane g;
        for (i64 k = 0; k < (i64)sizeof(g); k++) ((char *)&g)[k] = 0;
        g.plane_id = ids[i];
        if (drm2_ioctl(st->fd, DRM_IOCTL_MODE_GETPLANE, &g) != 0) continue;
        if (!(g.possible_crtcs & (1u << crtc_idx))) continue;
        unsigned int typ = 0;
        unsigned int pid_type = 0;
        unsigned long long tv = drm2_get_prop_value(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "type", &pid_type);
        typ = (unsigned int)tv;
        if (tv == (unsigned long long)-1) continue;
        if (typ == 2) continue; /* cursor */
        if (st->nplanes >= 8) break;
        struct drm_plane_info *pi = &st->planes[st->nplanes];
        for (i64 k = 0; k < (i64)sizeof(*pi); k++) ((char *)pi)[k] = 0;
        pi->id = ids[i];
        pi->type = typ;
        pi->zpos_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "zpos");
        pi->fb_id_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "FB_ID");
        pi->crtc_id_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "CRTC_ID");
        pi->src_x_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "SRC_X");
        pi->src_y_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "SRC_Y");
        pi->src_w_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "SRC_W");
        pi->src_h_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "SRC_H");
        pi->crtc_x_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "CRTC_X");
        pi->crtc_y_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "CRTC_Y");
        pi->crtc_w_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "CRTC_W");
        pi->crtc_h_id = drm2_find_prop(st->fd, ids[i], DRM_MODE_OBJECT_PLANE, "CRTC_H");
        if (!pi->fb_id_id || !pi->crtc_id_id || !pi->src_x_id || !pi->src_w_id ||
            !pi->crtc_x_id || !pi->crtc_w_id) {
            continue;
        }
        pi->valid = 1;
        st->nplanes++;
    }
    mlog("drm2 nplanes", st->nplanes);
    for (int i = 0; i < st->nplanes; i++) mlog("drm2 plane id", (i64)st->planes[i].id);
    (void)ncrtc; (void)crtcs;
    return st->nplanes > 0 ? 0 : -1;
}

static int drm2_plane_config(struct fb_drm_state2 *st, struct drm_atomic_req *r,
                             int pidx, unsigned int fb, int half, int allow_modeset) {
    struct drm_plane_info *pi = &st->planes[pidx];
    drm2_req_obj(r, pi->id);
    drm2_req_prop(r, pi->fb_id_id, (unsigned long long)fb);
    drm2_req_prop(r, pi->crtc_id_id, (unsigned long long)st->crtc_id);
    drm2_req_prop(r, pi->src_x_id, (unsigned long long)(half ? (800ULL << 16) : 0ULL));
    if (pi->src_y_id) drm2_req_prop(r, pi->src_y_id, 0);
    drm2_req_prop(r, pi->src_w_id, (unsigned long long)(800ULL << 16));
    if (pi->src_h_id) drm2_req_prop(r, pi->src_h_id, (unsigned long long)(2560ULL << 16));
    drm2_req_prop(r, pi->crtc_x_id, (unsigned long long)(half ? 800 : 0));
    if (pi->crtc_y_id) drm2_req_prop(r, pi->crtc_y_id, 0);
    drm2_req_prop(r, pi->crtc_w_id, 800);
    if (pi->crtc_h_id) drm2_req_prop(r, pi->crtc_h_id, 2560);
    if (pi->zpos_id) drm2_req_prop(r, pi->zpos_id, (unsigned long long)(half ? 1 : 0));
    (void)allow_modeset;
    return 0;
}

/* try all plane pairs until an atomic commit succeeds */
static int drm2_try_pairs(struct fb_drm_state2 *st, unsigned int fb) {
    for (int a = 0; a < st->nplanes; a++) {
        for (int b = 0; b < st->nplanes; b++) {
            if (a == b) continue;
            struct drm_atomic_req r;
            drm2_req_init(&r);
            drm2_req_obj(&r, st->crtc_id);
            if (st->crtc_prop_active) drm2_req_prop(&r, st->crtc_prop_active, 1);
            if (st->crtc_prop_mode) drm2_req_prop(&r, st->crtc_prop_mode, (unsigned long long)st->blob_id);
            drm2_req_obj(&r, st->conn_id);
            if (st->conn_prop_crtc) drm2_req_prop(&r, st->conn_prop_crtc, (unsigned long long)st->crtc_id);
            drm2_plane_config(st, &r, a, fb, 0, 1);
            drm2_plane_config(st, &r, b, fb, 1, 1);
            int ret = drm2_commit(st->fd, &r, DRM_MODE_ATOMIC_ALLOW_MODESET);
            mlog("drm2 pair try", (i64)a * 100 + b);
            mlog("drm2 pair ret", ret);
            if (ret == 0) {
                st->plane_a = a;
                st->plane_b = b;
                mlog("drm2 plane_a", (i64)st->planes[a].id);
                mlog("drm2 plane_b", (i64)st->planes[b].id);
                return 0;
            }
        }
    }
    return -1;
}

static int fb_drm_init2(struct fb_drm_state2 *st, struct fb_screen *s) {
    static unsigned int crtcs[8], conns[8], encs[8];
    static struct drm_mode_modeinfo modes[32];
    static unsigned int enc_ids[8];
    static unsigned int conn_encs[8];
    for (i64 i = 0; i < (i64)sizeof(*st); i++) ((char *)st)[i] = 0;
    st->fd = -1;
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev/dri", 0755);
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/dri/card0", S_IFCHR | 0666, makedev(226, 0));
    int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/dri/card0", 2, 0, 0, 0);
    if (fd < 0) { mlog("drm2 open fail", fd); return -1; }
    st->fd = fd;
    drm2_ioctl(fd, DRM_IOCTL_SET_MASTER, 0);

    struct drm_mode_card_res res;
    for (i64 i = 0; i < (i64)sizeof(res); i++) ((char *)&res)[i] = 0;
    res.crtc_id_ptr = (unsigned long long)(i64)crtcs;
    res.connector_id_ptr = (unsigned long long)(i64)conns;
    res.encoder_id_ptr = (unsigned long long)(i64)encs;
    res.count_crtcs = 8; res.count_connectors = 8; res.count_encoders = 8;
    if (drm2_ioctl(fd, DRM_IOCTL_MODE_GETRESOURCES, &res) != 0) { sys1(SYS_close, fd); return -1; }
    int ncrtc = (int)res.count_crtcs; if (ncrtc > 8) ncrtc = 8;
    int nconn = (int)res.count_connectors; if (nconn > 8) nconn = 8;

    int found = 0;
    int crtc_idx = -1;
    for (int pass = 0; pass < 2 && !found; pass++) {
        for (int i = 0; i < nconn && !found; i++) {
            struct drm_mode_get_connector c;
            for (i64 k = 0; k < (i64)sizeof(c); k++) ((char *)&c)[k] = 0;
            c.connector_id = conns[i];
            c.modes_ptr = (unsigned long long)(i64)modes;
            c.count_modes = 32;
            c.encoders_ptr = (unsigned long long)(i64)conn_encs;
            c.count_encoders = 8;
            if (drm2_ioctl(fd, DRM_IOCTL_MODE_GETCONNECTOR, &c) != 0) continue;
            if (c.connection != DRM_MODE_CONNECTED || c.count_modes == 0) continue;
            if (pass == 0 && c.connector_type != DRM_MODE_CONNECTOR_DSI) continue;
            unsigned int enc_id = c.encoder_id;
            if (!enc_id && c.count_encoders > 0) enc_id = conn_encs[0];
            unsigned int crtc_sel = 0;
            unsigned int possible = 0;
            if (enc_id) {
                struct drm_mode_get_encoder e;
                for (i64 k = 0; k < (i64)sizeof(e); k++) ((char *)&e)[k] = 0;
                e.encoder_id = enc_id;
                if (drm2_ioctl(fd, DRM_IOCTL_MODE_GETENCODER, &e) != 0) continue;
                possible = e.possible_crtcs;
                crtc_sel = e.crtc_id;
            }
            if (!crtc_sel) {
                for (int idx = 0; idx < ncrtc; idx++) {
                    if (possible & (1u << idx)) { crtc_sel = crtcs[idx]; crtc_idx = idx; break; }
                }
            } else {
                for (int idx = 0; idx < ncrtc; idx++) if (crtcs[idx] == crtc_sel) crtc_idx = idx;
            }
            if (!crtc_sel) continue;
            st->crtc_id = crtc_sel;
            st->conn_id = c.connector_id;
            {
                char *dst = (char *)&st->mode;
                char *srcm = (char *)&modes[0];
                for (i64 k = 0; k < (i64)sizeof(st->mode); k++) dst[k] = srcm[k];
            }
            found = 1;
        }
    }
    if (!found || crtc_idx < 0) { mlog("drm2 no crtc", 0); sys1(SYS_close, fd); return -1; }
    mlog("drm2 crtc", (i64)st->crtc_id);
    mlog("drm2 conn", (i64)st->conn_id);
    mlog("drm2 mode w", (i64)st->mode.hdisplay);
    mlog("drm2 mode h", (i64)st->mode.vdisplay);

    /* mode blob */
    {
        struct drm_mode_create_blob cb;
        for (i64 i = 0; i < (i64)sizeof(cb); i++) ((char *)&cb)[i] = 0;
        cb.data = (unsigned long long)(i64)&st->mode;
        cb.length = (unsigned int)sizeof(st->mode);
        int rb = (int)drm2_ioctl(fd, DRM_IOCTL_MODE_CREATEPROPBLOB, &cb);
        mlog("drm2 blob ret", rb);
        if (rb != 0) { sys1(SYS_close, fd); return -1; }
        st->blob_id = cb.blob_id;
    }
    st->crtc_prop_active = drm2_find_prop(fd, st->crtc_id, DRM_MODE_OBJECT_CRTC, "ACTIVE");
    st->crtc_prop_mode = drm2_find_prop(fd, st->crtc_id, DRM_MODE_OBJECT_CRTC, "MODE_ID");
    st->conn_prop_crtc = drm2_find_prop(fd, st->conn_id, DRM_MODE_OBJECT_CONNECTOR, "CRTC_ID");
    mlog("drm2 prop crtc_active", (i64)st->crtc_prop_active);
    mlog("drm2 prop crtc_mode", (i64)st->crtc_prop_mode);
    mlog("drm2 prop conn_crtc", (i64)st->conn_prop_crtc);
    if (!st->crtc_prop_active || !st->crtc_prop_mode || !st->conn_prop_crtc) {
        mlog("drm2 props missing", 0);
        sys1(SYS_close, fd);
        return -1;
    }

    if (drm2_enum_planes(st, ncrtc, crtcs, crtc_idx) != 0) { sys1(SYS_close, fd); return -1; }

    i64 w = st->mode.hdisplay, h = st->mode.vdisplay;
    for (int b = 0; b < 2; b++) {
        struct drm_mode_create_dumb cd;
        for (i64 k = 0; k < (i64)sizeof(cd); k++) ((char *)&cd)[k] = 0;
        cd.width = (unsigned int)w; cd.height = (unsigned int)h; cd.bpp = 32;
        if (drm2_ioctl(fd, DRM_IOCTL_MODE_CREATE_DUMB, &cd) != 0) { mlog("drm2 dumb fail", b); sys1(SYS_close, fd); return -1; }
        st->handle[b] = cd.handle;
        st->size[b] = (i64)cd.pitch * h;
        struct drm_mode_map_dumb md;
        for (i64 k = 0; k < (i64)sizeof(md); k++) ((char *)&md)[k] = 0;
        md.handle = cd.handle;
        if (drm2_ioctl(fd, DRM_IOCTL_MODE_MAP_DUMB, &md) != 0) { mlog("drm2 mapdumb fail", b); sys1(SYS_close, fd); return -1; }
        char *m = (char *)sys6(SYS_mmap, 0, st->size[b], FB_PROT_RW, FB_MAP_SHARED, fd, (i64)md.offset);
        if (!m || (i64)m == -1) { mlog("drm2 mmap fail", b); sys1(SYS_close, fd); return -1; }
        st->mem[b] = m;
        struct drm_mode_fb_cmd fc;
        for (i64 k = 0; k < (i64)sizeof(fc); k++) ((char *)&fc)[k] = 0;
        fc.width = (unsigned int)w; fc.height = (unsigned int)h;
        fc.pitch = cd.pitch; fc.bpp = 32; fc.depth = 24; fc.handle = cd.handle;
        if (drm2_ioctl(fd, DRM_IOCTL_MODE_ADDFB, &fc) != 0) { mlog("drm2 addfb fail", b); sys1(SYS_close, fd); return -1; }
        st->fb_id[b] = fc.fb_id;
    }
    mlog("drm2 fb0", (i64)st->fb_id[0]);
    mlog("drm2 fb1", (i64)st->fb_id[1]);

    if (drm2_try_pairs(st, st->fb_id[0]) != 0) {
        mlog("drm2 no plane pair", 0);
        sys1(SYS_close, fd);
        return -1;
    }
    /* paint buffer 0 with the caller-provided draw later; flip starts at buffer 1 */
    st->cur = 0;
    st->next = 1;
    s->mem = st->mem[0];
    s->w = w; s->h = h;
    s->stride = st->size[0] / (h > 0 ? h : 1);
    s->bpp = 32;
    s->scale = w >= 1200 ? 2 : 1;
    fb_sysfs_write(fb_bl_path, "3000");
    return 0;
}

static void fb_drm_commit2(struct fb_drm_state2 *st) {
    struct drm_atomic_req r;
    drm2_req_init(&r);
    drm2_req_obj(&r, st->crtc_id);
    drm2_req_prop(&r, st->crtc_prop_active, 1);
    drm2_req_obj(&r, st->conn_id);
    drm2_req_prop(&r, st->conn_prop_crtc, (unsigned long long)st->crtc_id);
    drm2_plane_config(st, &r, st->plane_a, st->fb_id[st->next], 0, 0);
    drm2_plane_config(st, &r, st->plane_b, st->fb_id[st->next], 1, 0);
    int ret = drm2_commit(st->fd, &r, 0);
    if (ret != 0) mlog("drm2 commit ret", ret);
    st->cur = st->next;
    st->next = 1 - st->next;
}
