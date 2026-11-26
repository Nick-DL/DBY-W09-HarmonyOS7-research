/*
 * drm_backend.cpp - DBY msm_drm backend (freestanding: raw syscalls only).
 *
 * The DBY panel uses two atomic scanout planes for one framebuffer, as
 * verified by the recovery display backend in work/boot-image/h7/fb_screen.h.
 * Keep the legacy SETCRTC path for diagnostics and initial mode setup.
 */
#include "drm_backend.h"
#include "drm_uapi.h"
#include "syscalls.h"

namespace {

int g_fd = -1;
uint32_t g_crtc = 0;
uint32_t g_conn = 0;
uint32_t g_width = 0;
uint32_t g_height = 0;
uint32_t g_refresh = 0;
struct dby_drm_modeinfo g_mode;
int g_crtcIndex = -1;
bool g_isDsi = false;

enum SplitProperty {
    Fb, Crtc, SourceX, SourceY, SourceWidth, SourceHeight,
    DestX, DestY, DestWidth, DestHeight, Zpos, SplitPropertyCount
};

constexpr const char *splitPropertyNames[] = {
    "FB_ID", "CRTC_ID", "SRC_X", "SRC_Y", "SRC_W", "SRC_H",
    "CRTC_X", "CRTC_Y", "CRTC_W", "CRTC_H", "zpos",
};

struct SplitPlane {
    uint32_t id;
    uint32_t properties[SplitPropertyCount];
};

struct SplitScanout {
    SplitPlane planes[2];
    uint32_t format;
} g_split;

template <class T>
uint64_t user_pointer(T *p)
{
    return reinterpret_cast<uintptr_t>(p);
}

bool name_matches(const char *name, const char *expected)
{
    while (*expected && *name == *expected) {
        ++name;
        ++expected;
    }
    return *name == *expected;
}

void memzero(void *p, size_t n)
{
    unsigned char *b = (unsigned char *)p;
    for (size_t i = 0; i < n; i++) {
        b[i] = 0;
    }
}

void memcopy(void *d, const void *s, size_t n)
{
    unsigned char *dd = (unsigned char *)d;
    const unsigned char *ss = (const unsigned char *)s;
    for (size_t i = 0; i < n; i++) {
        dd[i] = ss[i];
    }
}

/* copy a single connected connector's preferred mode into g_mode */
int probe_mode(uint32_t conn_id)
{
    struct dby_drm_mode_get_connector c;
    memzero(&c, sizeof(c));
    c.connector_id = conn_id;
    c.count_modes = 64;
    struct dby_drm_modeinfo modes[64];
    uint32_t enc_ids[8] = {};
    memzero(modes, sizeof(modes));
    c.modes_ptr = (uint64_t)(uintptr_t)modes;
    c.encoders_ptr = (uint64_t)(uintptr_t)enc_ids;
    c.count_encoders = 8;
    int rc = dby_ioctl(g_fd, DBY_DRM_IOCTL_MODE_GETCONNECTOR, &c);
    if (rc != 0) {
        return rc;
    }
    if (c.connection != DBY_DRM_MODE_CONNECTED || c.count_modes == 0) {
        return -19;
    }
    if (!c.encoder_id && (c.count_encoders == 0 || c.count_encoders > 8)) {
        return -6;
    }
    g_conn = conn_id;
    if (c.count_modes > 64) {
        return -75;
    }
    g_isDsi = c.connector_type == 16;
    g_mode = modes[0];
    if (g_isDsi) {
        for (uint32_t i = 0; i < c.count_modes; ++i) {
            if (modes[i].hdisplay == 1600 && modes[i].vdisplay == 2560 && modes[i].vrefresh == 60) {
                g_mode = modes[i];
                break;
            }
        }
    }
    g_width = g_mode.hdisplay;
    g_height = g_mode.vdisplay;
    g_refresh = g_mode.vrefresh;
    /* encoder -> crtc */
    struct dby_drm_mode_get_encoder e;
    memzero(&e, sizeof(e));
    e.encoder_id = c.encoder_id ? c.encoder_id : enc_ids[0];
    rc = dby_ioctl(g_fd, DBY_DRM_IOCTL_MODE_GETENCODER, &e);
    if (rc != 0) {
        return rc;
    }
    g_crtc = e.crtc_id;
    return g_crtc ? 0 : -61;
}


int collect_split_planes(uint32_t format, SplitPlane *planes, uint32_t &planeCount)
{
    if (g_fd < 0 || !g_isDsi || g_crtcIndex < 0 ||
        g_width != 1600 || g_height != 2560 || g_refresh != 60) {
        return -95;
    }

    dby_drm_set_client_cap cap = {DBY_DRM_CLIENT_CAP_ATOMIC, 1};
    int rc = dby_ioctl(g_fd, DBY_DRM_IOCTL_SET_CLIENT_CAP, &cap);
    if (rc != 0) {
        return rc;
    }

    uint32_t ids[64];
    dby_drm_mode_get_plane_res res = {user_pointer(ids), 64, 0};
    rc = dby_ioctl(g_fd, DBY_DRM_IOCTL_MODE_GETPLANERESOURCES, &res);
    if (rc != 0 || res.count_planes > 64) {
        return rc != 0 ? rc : -75;
    }

    planeCount = 0;
    for (uint32_t i = 0; i < res.count_planes; ++i) {
        uint32_t formats[128];
        dby_drm_mode_get_plane plane = {ids[i], 0, 0, 0, 0, 128, user_pointer(formats)};
        if (dby_ioctl(g_fd, DBY_DRM_IOCTL_MODE_GETPLANE, &plane) != 0 ||
            !(plane.possible_crtcs & (1U << g_crtcIndex)) ||
            (plane.crtc_id != 0 && plane.crtc_id != g_crtc) ||
            plane.count_format_types > 128) {
            continue;
        }

        bool supportsFormat = false;
        for (uint32_t j = 0; j < plane.count_format_types; ++j) {
            supportsFormat |= formats[j] == format;
        }
        if (!supportsFormat) {
            continue;
        }

        uint32_t propertyIds[128];
        uint64_t values[128];
        dby_drm_mode_object_properties req = {
            user_pointer(propertyIds), user_pointer(values), 128, plane.plane_id,
            DBY_DRM_MODE_OBJECT_PLANE, 0,
        };
        if (dby_ioctl(g_fd, DBY_DRM_IOCTL_MODE_OBJ_GETPROPERTIES, &req) != 0 || req.count_props > 128) {
            continue;
        }

        SplitPlane &candidate = planes[planeCount];
        memzero(&candidate, sizeof(candidate));
        candidate.id = plane.plane_id;
        bool isDisplayPlane = false;
        for (uint32_t j = 0; j < req.count_props; ++j) {
            dby_drm_mode_get_property property;
            memzero(&property, sizeof(property));
            property.prop_id = propertyIds[j];
            if (dby_ioctl(g_fd, DBY_DRM_IOCTL_MODE_GETPROPERTY, &property) != 0) {
                continue;
            }
            property.name[sizeof(property.name) - 1] = 0;
            if (name_matches(property.name, "type")) {
                isDisplayPlane = values[j] == DBY_DRM_PLANE_TYPE_PRIMARY ||
                                 values[j] == DBY_DRM_PLANE_TYPE_OVERLAY;
            }
            if (!(property.flags & DBY_DRM_MODE_PROP_IMMUTABLE)) {
                for (unsigned k = 0; k < SplitPropertyCount; ++k) {
                    if (name_matches(property.name, splitPropertyNames[k])) {
                        candidate.properties[k] = property.prop_id;
                        break;
                    }
                }
            }
        }
        bool hasRequiredProperties = isDisplayPlane;
        for (unsigned k = 0; k < Zpos; ++k) {
            hasRequiredProperties &= candidate.properties[k] != 0;
        }
        if (hasRequiredProperties) {
            ++planeCount;
        }
    }
    return planeCount >= 2 ? 0 : -95;
}

int commit_split(const SplitPlane &left, const SplitPlane &right, uint32_t fb, uint32_t flags)
{
    uint32_t objects[] = {left.id, right.id};
    uint32_t propertyCounts[2] = {};
    uint32_t properties[2 * SplitPropertyCount];
    uint64_t values[2 * SplitPropertyCount];
    uint32_t count = 0;
    const SplitPlane *planes[] = {&left, &right};

    for (unsigned half = 0; half < 2; ++half) {
        const uint64_t x = half * (g_width / 2);
        const uint64_t planeValues[] = {
            fb, g_crtc, x << 16, 0, uint64_t(g_width / 2) << 16, uint64_t(g_height) << 16,
            x, 0, g_width / 2, g_height, half,
        };
        for (unsigned k = 0; k < SplitPropertyCount; ++k) {
            if (planes[half]->properties[k] != 0) {
                properties[count] = planes[half]->properties[k];
                values[count++] = planeValues[k];
                ++propertyCounts[half];
            }
        }
    }

    dby_drm_mode_atomic req = {
        flags, 2, user_pointer(objects), user_pointer(propertyCounts),
        user_pointer(properties), user_pointer(values), 0, 0,
    };
    return dby_ioctl(g_fd, DBY_DRM_IOCTL_MODE_ATOMIC, &req);
}

} /* namespace */

extern "C" int dby_drm_init(const char *card_path)
{
    g_fd = dby_open(card_path, DBY_O_RDWR | DBY_O_CLOEXEC, 0);
    if (g_fd < 0) {
        return g_fd;
    }
    struct dby_drm_mode_card_res res;
    memzero(&res, sizeof(res));
    uint32_t crtcs[16];
    uint32_t conns[16];
    memzero(crtcs, sizeof(crtcs));
    memzero(conns, sizeof(conns));
    res.crtc_id_ptr = (uint64_t)(uintptr_t)crtcs;
    res.connector_id_ptr = (uint64_t)(uintptr_t)conns;
    res.count_crtcs = 16;
    res.count_connectors = 16;
    int rc = dby_ioctl(g_fd, DBY_DRM_IOCTL_MODE_GETRESOURCES, &res);
    if (rc != 0) {
        dby_close(g_fd);
        g_fd = -1;
        return rc;
    }
    uint32_t nc = res.count_connectors < 16 ? res.count_connectors : 16;
    int failure = -19;
    for (uint32_t i = 0; i < nc; i++) {
        rc = probe_mode(conns[i]);
        if (rc == 0) {
            for (uint32_t j = 0; j < res.count_crtcs && j < 16; ++j) {
                if (crtcs[j] == g_crtc) {
                    g_crtcIndex = (int)j;
                    break;
                }
            }
            return 0;
        }
        if (rc != -19) failure = rc;
    }
    dby_close(g_fd);
    g_fd = -1;
    return failure;
}

extern "C" void dby_drm_deinit(void)
{
    if (g_fd >= 0) {
        dby_close(g_fd);
        g_fd = -1;
    }
    g_crtcIndex = -1;
    g_split.format = 0;
}

extern "C" int dby_drm_fd(void) { return g_fd; }
extern "C" uint32_t dby_drm_width(void) { return g_width; }
extern "C" uint32_t dby_drm_height(void) { return g_height; }
extern "C" uint32_t dby_drm_refresh(void) { return g_refresh; }

extern "C" int dby_drm_wait_vblank(uint32_t *sequence, uint64_t *timestamp_ns)
{
    if (g_fd < 0 || g_crtcIndex < 0 || g_crtcIndex >= 32)
        return -19;
    union VBlank {
        struct { uint32_t type, sequence; uint64_t signal; } request;
        struct { uint32_t type, sequence; int64_t seconds, microseconds; } reply;
    } vblank{};
    static_assert(sizeof(VBlank) == 24, "DRM WAIT_VBLANK ABI");
    constexpr uint32_t relative = 1;
    vblank.request.type = relative | (static_cast<uint32_t>(g_crtcIndex) << 1);
    vblank.request.sequence = 1;
    int rc = dby_ioctl(g_fd, DBY_DRM_IOWR(0x3a, VBlank), &vblank);
    if (rc != 0)
        return rc;
    *sequence = vblank.reply.sequence;
    *timestamp_ns = static_cast<uint64_t>(vblank.reply.seconds) * 1000000000ull +
                    static_cast<uint64_t>(vblank.reply.microseconds) * 1000ull;
    return 0;
}

extern "C" int dby_drm_alloc_dumb(uint32_t w, uint32_t h, uint32_t bpp,
                                  uint32_t *handle, uint32_t *pitch, uint64_t *size)
{
    struct dby_drm_mode_create_dumb cd;
    memzero(&cd, sizeof(cd));
    cd.width = w;
    cd.height = h;
    cd.bpp = bpp;
    if (dby_ioctl(g_fd, DBY_DRM_IOCTL_MODE_CREATE_DUMB, &cd) != 0) {
        return -1;
    }
    *handle = cd.handle;
    *pitch = cd.pitch;
    *size = cd.size;
    return 0;
}

extern "C" int dby_drm_map_dumb(uint32_t handle, uint64_t size, void **addr)
{
    struct dby_drm_mode_map_dumb md;
    memzero(&md, sizeof(md));
    md.handle = handle;
    if (dby_ioctl(g_fd, DBY_DRM_IOCTL_MODE_MAP_DUMB, &md) != 0) {
        return -1;
    }
    void *p = dby_mmap(0, (size_t)size, DBY_PROT_READ | DBY_PROT_WRITE, DBY_MAP_SHARED, g_fd, (long)md.offset);
    if (!p) {
        return -1;
    }
    *addr = p;
    return 0;
}

extern "C" int dby_drm_destroy_dumb(uint32_t handle)
{
    struct dby_drm_mode_destroy_dumb dd;
    memzero(&dd, sizeof(dd));
    dd.handle = handle;
    return dby_ioctl(g_fd, DBY_DRM_IOCTL_MODE_DESTROY_DUMB, &dd);
}

extern "C" int dby_drm_export_fd(uint32_t handle, int *fd_out)
{
    struct dby_drm_prime_handle ph;
    memzero(&ph, sizeof(ph));
    ph.handle = handle;
    ph.flags = DBY_O_CLOEXEC;
    ph.fd = -1;
    if (dby_ioctl(g_fd, DBY_DRM_IOCTL_PRIME_HANDLE_TO_FD, &ph) != 0) {
        return -1;
    }
    *fd_out = ph.fd;
    return 0;
}

extern "C" int dby_drm_import_fd(int fd, uint32_t *handle_out)
{
    struct dby_drm_prime_handle ph;
    memzero(&ph, sizeof(ph));
    ph.fd = fd;
    ph.handle = 0;
    if (dby_ioctl(g_fd, DBY_DRM_IOCTL_PRIME_FD_TO_HANDLE, &ph) != 0) {
        return -1;
    }
    *handle_out = ph.handle;
    return 0;
}

extern "C" int dby_drm_add_fb_dumb(uint32_t handle, uint32_t w, uint32_t h, uint32_t pitch,
                                   uint32_t drm_fmt, uint32_t *fb_id)
{
    struct dby_drm_mode_fb_cmd2 fc;
    memzero(&fc, sizeof(fc));
    fc.width = w;
    fc.height = h;
    fc.pixel_format = drm_fmt;
    fc.handles[0] = handle;
    fc.pitches[0] = pitch;
    if (dby_ioctl(g_fd, DBY_DRM_IOCTL_MODE_ADDFB2, &fc) != 0) {
        return -1;
    }
    *fb_id = fc.fb_id;
    return 0;
}

extern "C" int dby_drm_add_fb_fd(int fd, uint32_t w, uint32_t h, uint32_t pitch,
                                 uint32_t drm_fmt, uint32_t *fb_id)
{
    uint32_t handle = 0;
    if (dby_drm_import_fd(fd, &handle) != 0) {
        return -1;
    }
    int result = dby_drm_add_fb_dumb(handle, w, h, pitch, drm_fmt, fb_id);
    // ADDFB2 takes its own GEM reference. This backend owns the import handle.
    struct GemClose { uint32_t handle; uint32_t pad; } request = {handle, 0};
    constexpr unsigned long gemClose = (1UL << 30) | (sizeof(GemClose) << 16) | ('d' << 8) | 0x09;
    dby_ioctl(g_fd, gemClose, &request);
    return result;
}

extern "C" int dby_drm_remove_fb(uint32_t fb_id)
{
    return dby_ioctl(g_fd, DBY_DRM_IOWR(0xAF, uint32_t), &fb_id);
}

extern "C" int dby_drm_set_crtc(uint32_t fb_id)
{
    struct dby_drm_mode_crtc c;
    memzero(&c, sizeof(c));
    c.crtc_id = g_crtc;
    c.fb_id = fb_id;
    c.set_connectors_ptr = (uint64_t)(uintptr_t)&g_conn;
    c.count_connectors = 1;
    c.mode_valid = 1;
    memcopy(&c.mode, &g_mode, sizeof(g_mode));
    return dby_ioctl(g_fd, DBY_DRM_IOCTL_MODE_SETCRTC, &c);
}


extern "C" int dby_drm_probe_split(uint32_t format)
{
    SplitPlane planes[64];
    uint32_t count = 0;
    return collect_split_planes(format, planes, count);
}

extern "C" int dby_drm_present_split(uint32_t fb_id, uint32_t format)
{
    if (fb_id == 0 || format == 0) {
        return -22;
    }
    if (g_split.format != 0) {
        // Keep one plane pair and pixel format for this scanout session.
        if (g_split.format != format) {
            return -95;
        }
        return commit_split(g_split.planes[0], g_split.planes[1], fb_id, 0);
    }

    SplitPlane planes[64];
    uint32_t count = 0;
    int rc = collect_split_planes(format, planes, count);
    if (rc != 0) {
        return rc;
    }

    // The recovery path first established the mode with legacy SETCRTC.
    // Preserve an already active 60 Hz mode to avoid a redundant modeset.
    dby_drm_mode_crtc current = {};
    current.crtc_id = g_crtc;
    rc = dby_ioctl(g_fd, DBY_DRM_IOCTL_MODE_GETCRTC, &current);
    if (rc != 0) {
        return rc;
    }
    if (!current.mode_valid || current.mode.clock != g_mode.clock ||
        current.mode.hdisplay != g_mode.hdisplay || current.mode.vdisplay != g_mode.vdisplay ||
        current.mode.vrefresh != g_mode.vrefresh) {
        rc = dby_drm_set_crtc(fb_id);
        if (rc != 0) {
            return rc;
        }
    }

    // Test pairs without modesetting. Do the first actual update only for a
    // pair accepted by the driver, then reuse it for subsequent frames.
    int lastError = -95;
    for (uint32_t i = 0; i < count; ++i) {
        for (uint32_t j = 0; j < count; ++j) {
            if (i == j) {
                continue;
            }
            rc = commit_split(planes[i], planes[j], fb_id, DBY_DRM_MODE_ATOMIC_TEST_ONLY);
            if (rc == -13 || rc == -1) {
                return rc;
            }
            if (rc != 0) {
                lastError = rc;
                continue;
            }
            rc = commit_split(planes[i], planes[j], fb_id, 0);
            if (rc == 0) {
                g_split.planes[0] = planes[i];
                g_split.planes[1] = planes[j];
                g_split.format = format;
            }
            return rc;
        }
    }
    return lastError;
}

/* DRM_IOCTL_SET_MASTER = 0x1e, DROP_MASTER = 0x1f (no args) */
extern "C" int dby_drm_set_master(void)
{
    return dby_ioctl(g_fd, DBY_DRM_IOCTL_SET_MASTER, nullptr);
}

namespace {
struct dby_saved_crtc {
    struct dby_drm_mode_crtc crtc;
    int valid;
} g_saved;
}

extern "C" int dby_drm_drop_master(void)
{
    return dby_ioctl(g_fd, DBY_DRM_IOCTL_DROP_MASTER, nullptr);
}

extern "C" int dby_drm_save_state(void)
{
    if (g_fd < 0) {
        return -1;
    }
    struct dby_drm_mode_crtc c;
    memzero(&c, sizeof(c));
    c.crtc_id = g_crtc;
    if (dby_ioctl(g_fd, DBY_DRM_IOCTL_MODE_GETCRTC, &c) != 0) {
        return -2;
    }
    g_saved.crtc = c;
    g_saved.valid = 1;
    return 0;
}

extern "C" int dby_drm_restore_state(void)
{
    if (!g_saved.valid) {
        return -1;
    }
    if (g_saved.crtc.fb_id == 0) {
        return 0;
    }
    struct dby_drm_mode_crtc c;
    memzero(&c, sizeof(c));
    c.crtc_id = g_crtc;
    c.fb_id = g_saved.crtc.fb_id;
    c.set_connectors_ptr = (uint64_t)(uintptr_t)&g_conn;
    c.count_connectors = 1;
    c.mode_valid = g_saved.crtc.mode_valid;
    memcopy(&c.mode, &g_saved.crtc.mode, sizeof(g_saved.crtc.mode));
    return dby_ioctl(g_fd, DBY_DRM_IOCTL_MODE_SETCRTC, &c);
}

extern "C" void dby_drm_fill_bars(void *addr, uint32_t w, uint32_t h, uint32_t pitch)
{
    static const uint32_t bars[4] = {0xFFFF0000u, 0xFF00FF00u, 0xFF0000FFu, 0xFFFFFFFFu};
    unsigned char *base = (unsigned char *)addr;
    for (uint32_t y = 0; y < h; y++) {
        uint32_t *row = (uint32_t *)(base + (size_t)y * pitch);
        for (uint32_t x = 0; x < w; x++) {
            row[x] = bars[(x * 4) / (w ? w : 1)];
        }
    }
}

extern "C" int dby_drm_present_test_frame(int keep_seconds)
{
    if (g_fd < 0) {
        return -1;
    }
    uint32_t handle = 0;
    uint32_t pitch = 0;
    uint64_t size = 0;
    if (dby_drm_alloc_dumb(g_width, g_height, 32, &handle, &pitch, &size) != 0) {
        return -2;
    }
    void *addr = 0;
    if (dby_drm_map_dumb(handle, size, &addr) != 0) {
        dby_drm_destroy_dumb(handle);
        return -3;
    }
    dby_drm_fill_bars(addr, g_width, g_height, pitch);
    uint32_t fb = 0;
    if (dby_drm_add_fb_dumb(handle, g_width, g_height, pitch, DBY_DRM_FORMAT_XRGB8888, &fb) != 0) {
        dby_munmap(addr, (size_t)size);
        dby_drm_destroy_dumb(handle);
        return -4;
    }
    dby_drm_set_master();
    int r = dby_drm_set_crtc(fb);
    if (r != 0) {
        return -5;
    }
    dby_sleep_ms((long)keep_seconds * 1000L);
    return 0;
}

