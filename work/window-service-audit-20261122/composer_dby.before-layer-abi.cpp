/*
 * composer_dby.cpp - DBY replacement for H7 libdisplay_composer_vdi_impl.z.so.
 *
 * Implements the C-ABI VDI surface that H7's libdisplay_composer_service_1.5
 * loads by dlsym (see abi/composer_service_dlsym_names.txt).  The first-frame
 * subset is real (msm DRM legacy SETCRTC + dumb/PRIME framebuffers); the rest
 * of the 81-name surface is emitted as -5 stubs by composer_stubs.inc.
 */
#include "composer_c_abi.h"
#include "drm_uapi.h"
#include "drm_backend.h"
#include "syscalls.h"

static constexpr int32_t DBY_OK = 0;
static constexpr int32_t DBY_PARAM_ERR = -2;
static constexpr int32_t DBY_NOT_SUPPORT = -5;

namespace {

struct DbyLayer {
    int used;
    uint32_t id;
    uint32_t zorder;
    LayerInfo info;
    LayerAlpha alpha;
    IRect crop;
    IRect region;
    IRect visible;
    CompositionType comp;
    BlendType blend;
    MaskInfo mask;
    LayerColor color;
    bool preMul;
    TransformType transform;
    bool hasBuf;
    BufferHandle buf;
};

DbyLayer g_layers[16];
uint32_t g_nextLayerId = 1;

bool g_inited = false;
bool g_hasClient = false;
BufferHandle g_client;
int g_clientFence = -1;
uint32_t g_scanoutFb = 0;
IRect g_clientCrop;
bool g_vsyncEnabled = false;
DispPowerStatus g_power = 0;
uint32_t g_backlight = 200;

void (*g_hotPlugCb)(uint32_t, bool, void *) = nullptr;
void *g_hotPlugData = nullptr;
void (*g_vblankCb)(uint32_t, uint64_t, void *) = nullptr;
void *g_vblankData = nullptr;
void (*g_refreshCb)(uint32_t, void *) = nullptr;
void *g_refreshData = nullptr;
void (*g_seamlessCb)(uint32_t, void *) = nullptr;
void *g_seamlessData = nullptr;
void (*g_vblankIdleCb)(uint32_t, void *) = nullptr;
void *g_vblankIdleData = nullptr;

void Trace(const char *event, uint64_t a, uint64_t b, uint64_t c, uint64_t d,
           uint64_t e, uint64_t f);

#ifdef DBY_REPLAY_HOTPLUG
alignas(16) unsigned char g_hotPlugReplayStack[64 * 1024];
bool g_hotPlugReplayStarted = false;

void SleepMs(long ms)
{
    long ts[2] = {ms / 1000, (ms % 1000) * 1000000L};
    dby_syscall6(DBY_SYS_nanosleep, reinterpret_cast<long>(ts), 0, 0, 0, 0, 0);
}

void StartHotPlugReplay()
{
    if (g_hotPlugReplayStarted || g_hotPlugCb == nullptr) {
        return;
    }
    g_hotPlugReplayStarted = true;
    constexpr long threads = 0x50f11;
    /* VM|FS|FILES|SIGHAND|THREAD|SYSVSEM|SIGCHLD */
    long child = dby_syscall6(220, threads,
                              reinterpret_cast<long>(g_hotPlugReplayStack +
                                                     sizeof(g_hotPlugReplayStack)),
                              0, 0, 0, 0);
    if (child == 0) {
        SleepMs(5000);
        if (g_hotPlugCb != nullptr) {
            Trace("HOTPLUG_REPLAY", 0, 0, 1, 0, 0, 0);
            g_hotPlugCb(0, true, g_hotPlugData);
        }
        dby_syscall6(93, 0, 0, 0, 0, 0, 0);
        for (;;) {
        }
    }
}
#else
void StartHotPlugReplay()
{
}
#endif

#ifdef DBY_TRACE
void Trace(const char *event, uint64_t a, uint64_t b, uint64_t c, uint64_t d,
           uint64_t e, uint64_t f)
{
    constexpr int O_WRONLY = 01;
    constexpr int O_CREAT = 0100;
    constexpr int O_APPEND = 02000;
    char line[256];
    size_t pos = 0;
    const char *values[] = {" event=", " a=", " b=", " c=", " d=", " e=", " f="};
    const uint64_t numbers[] = {0, a, b, c, d, e, f};
    for (uint32_t field = 0; field < 7; ++field) {
        const char *prefix = field == 0 ? event : values[field];
        for (size_t i = 0; prefix[i] != 0 && pos + 1 < sizeof(line); ++i) {
            line[pos++] = prefix[i];
        }
        if (field == 0) {
            continue;
        }
        uint64_t value = numbers[field];
        char digits[16];
        unsigned count = 0;
        do {
            unsigned digit = (unsigned)(value & 0xf);
            digits[count++] = (char)(digit < 10 ? '0' + digit : 'a' + digit - 10);
            value >>= 4;
        } while (value != 0 && count < sizeof(digits));
        while (count != 0 && pos + 1 < sizeof(line)) {
            line[pos++] = digits[--count];
        }
    }
    if (pos + 1 < sizeof(line)) {
        line[pos++] = '\n';
    }
    int fd = dby_open("/vendor/log/dby-composer-trace.log",
                      O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd >= 0) {
        dby_write(fd, line, pos);
        dby_close(fd);
    }
}
#else
void Trace(const char *, uint64_t, uint64_t, uint64_t, uint64_t,
           uint64_t, uint64_t)
{
}
#endif

void memzero(void *p, size_t n)
{
    unsigned char *b = (unsigned char *)p;
    for (size_t i = 0; i < n; i++) {
        b[i] = 0;
    }
}

DbyLayer *FindLayer(uint32_t layerId)
{
    for (size_t i = 0; i < sizeof(g_layers) / sizeof(g_layers[0]); i++) {
        if (g_layers[i].used && g_layers[i].id == layerId) {
            return &g_layers[i];
        }
    }
    return nullptr;
}

uint64_t NowNs()
{
    /* clock_gettime(CLOCK_MONOTONIC) = 113 on arm64; enough for a timestamp */
    struct {
        int64_t sec;
        int64_t nsec;
    } ts{};
    dby_syscall6(113, 1, (long)&ts, 0, 0, 0, 0);
    return (uint64_t)ts.sec * 1000000000ull + (uint64_t)ts.nsec;
}


#ifdef DBY_SOFTWARE_VSYNC
extern "C" int pthread_create(unsigned long *, const void *, void *(*)(void *), void *);
extern "C" int pthread_join(unsigned long, void **);
unsigned long g_softVsyncThread = 0;
int g_softVsyncRunning = 0;
void *SoftVsyncLoop(void *)
{
    unsigned ticks = 0;
    while (__atomic_load_n(&g_softVsyncRunning, __ATOMIC_ACQUIRE)) {
        long interval[2] = {0, 16666667};
        long slept = dby_syscall6(DBY_SYS_nanosleep, (long)interval, 0, 0, 0, 0, 0);
        if (slept != 0 && slept != -4) {
            Trace("SOFT_VBLANK_SLEEP_FAIL", (uint64_t)slept, 0, 0, 0, 0, 0);
            __atomic_store_n(&g_softVsyncRunning, 0, __ATOMIC_RELEASE);
            return nullptr;
        }
        if (!__atomic_load_n(&g_vsyncEnabled, __ATOMIC_ACQUIRE)) continue;
        auto callback = __atomic_load_n(&g_vblankCb, __ATOMIC_ACQUIRE);
        if (!callback) continue;
        auto data = __atomic_load_n(&g_vblankData, __ATOMIC_ACQUIRE);
        uint64_t timestamp = NowNs();
        if (++ticks <= 3 || ticks % 120 == 0)
            Trace("SOFT_VBLANK", ticks, timestamp, 0, 0, 0, 0);
        callback(0, timestamp, data);
    }
    return nullptr;
}
void StartSoftVsync()
{
    if (!__atomic_load_n(&g_vsyncEnabled, __ATOMIC_ACQUIRE) ||
        !__atomic_load_n(&g_vblankCb, __ATOMIC_ACQUIRE)) return;
    int expected = 0;
    if (!__atomic_compare_exchange_n(&g_softVsyncRunning, &expected, 1, false,
            __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE)) return;
    int rc = pthread_create(&g_softVsyncThread, nullptr, SoftVsyncLoop, nullptr);
    if (rc != 0) __atomic_store_n(&g_softVsyncRunning, 0, __ATOMIC_RELEASE);
    Trace("SOFT_VBLANK_THREAD", (uint64_t)(int64_t)rc, 0, 0, 0, 0, 0);
}
void StopSoftVsync()
{
    if (__atomic_exchange_n(&g_softVsyncRunning, 0, __ATOMIC_ACQ_REL))
        pthread_join(g_softVsyncThread, nullptr);
}
#else
void StartSoftVsync() {}
void StopSoftVsync() {}
#endif

} /* namespace */

extern "C" int32_t InitDisplay()
{
    if (g_inited) {
        return DBY_OK;
    }
    if (dby_drm_init("/dev/dri/card0") != 0) {
        return DBY_NOT_SUPPORT;
    }
    const uint32_t w = dby_drm_width();
    const uint32_t h = dby_drm_height();
    if (w == 0 || h == 0) {
        dby_drm_deinit();
        return DBY_NOT_SUPPORT;
    }
    g_inited = true;
    Trace("INIT", w, h, dby_drm_refresh(), 0, 0, 0);
    if (g_hotPlugCb != nullptr) {
        Trace("HOTPLUG_INIT", 0, 1, 0, 0, 0, 0);
        g_hotPlugCb(0, true, g_hotPlugData);
    }
    return DBY_OK;
}

extern "C" int32_t DeinitDisplay()
{
    StopSoftVsync();
    if (g_hasClient) {
        dby_close(g_client.fd);
        g_hasClient = false;
    }
    if (g_clientFence >= 0) {
        dby_close(g_clientFence);
        g_clientFence = -1;
    }
    if (g_inited) {
        if (g_scanoutFb) {
            dby_drm_remove_fb(g_scanoutFb);
            g_scanoutFb = 0;
        }
        dby_drm_drop_master();
    }
    dby_drm_deinit();
    g_inited = false;
    return DBY_OK;
}

extern "C" int32_t RegHotPlugCallback(void *p0, void *p1)
{
    if (p0 != nullptr && !g_inited && InitDisplay() != DBY_OK) {
        return DBY_NOT_SUPPORT;
    }
    g_hotPlugCb = (void (*)(uint32_t, bool, void *))p0;
    g_hotPlugData = p1;
    Trace("REG_HOTPLUG", g_inited, g_hotPlugCb != nullptr, 0, 0, 0, 0);
    if (g_inited && g_hotPlugCb != nullptr) {
        Trace("HOTPLUG_REGISTERED", 0, 1, 0, 0, 0, 0);
#ifdef DBY_REPLAY_HOTPLUG
        /* The synchronous callback can race RSScreenManager construction. */
        StartHotPlugReplay();
#else
        g_hotPlugCb(0, true, g_hotPlugData);
#endif
    }
    return DBY_OK;
}

extern "C" int32_t GetDisplayCapability(uint32_t p0, DisplayCapability *p1)
{
    (void)p0;
    if (p1 == nullptr) {
        return DBY_PARAM_ERR;
    }
    if (!g_inited && InitDisplay() != DBY_OK) {
        return DBY_NOT_SUPPORT;
    }
    p1->type = 9; /* DISP_INTF_MIPI */
    p1->phyWidth = 0;
    p1->phyHeight = 0;
    p1->supportLayers = 8;
    p1->virtualDispCount = 0;
    p1->supportWriteBack = 0;
    p1->propertyCount = 0;
    return DBY_OK;
}

extern "C" int32_t GetDisplaySupportedModes(uint32_t p0, void *p1)
{
    (void)p0;
    if (p1 == nullptr) {
        return DBY_PARAM_ERR;
    }
    if (!g_inited && InitDisplay() != DBY_OK) {
        return DBY_NOT_SUPPORT;
    }
    DisplayModeInfo m;
    memzero(&m, sizeof(m));
    m.width = (int32_t)dby_drm_width();
    m.height = (int32_t)dby_drm_height();
    m.freshRate = dby_drm_refresh() ? dby_drm_refresh() : 60;
    m.id = 0;
    AbiVectorPush<DisplayModeInfo>((Vec3 *)p1, m);
    Trace("MODES", m.width, m.height, m.freshRate, 0, 0, 0);
    return DBY_OK;
}

extern "C" int32_t GetDisplayMode(uint32_t p0, uint32_t *p1)
{
    (void)p0;
    if (p1 == nullptr) {
        return DBY_PARAM_ERR;
    }
    *p1 = 0;
    return DBY_OK;
}

extern "C" int32_t SetDisplayMode(uint32_t p0, uint32_t p1)
{
    (void)p0;
    return p1 == 0 ? DBY_OK : DBY_PARAM_ERR;
}

extern "C" int32_t GetDisplayPowerStatus(uint32_t p0, DispPowerStatus *p1)
{
    (void)p0;
    if (p1 == nullptr) {
        return DBY_PARAM_ERR;
    }
    *p1 = g_power;
    return DBY_OK;
}

extern "C" int32_t SetDisplayPowerStatus(uint32_t p0, DispPowerStatus p1)
{
    (void)p0;
    g_power = p1;
    return DBY_OK;
}

extern "C" int32_t GetDisplayBacklight(uint32_t p0, uint32_t *p1)
{
    (void)p0;
    if (p1 == nullptr) {
        return DBY_PARAM_ERR;
    }
    *p1 = g_backlight;
    return DBY_OK;
}

extern "C" int32_t SetDisplayBacklight(uint32_t p0, uint32_t p1)
{
    (void)p0;
    g_backlight = p1;
    return DBY_OK;
}

extern "C" int32_t GetDisplayProperty(uint32_t p0, uint32_t p1, uint64_t *p2)
{
    (void)p0;
    (void)p1;
    if (p2 == nullptr) {
        return DBY_PARAM_ERR;
    }
    *p2 = 0;
    return DBY_OK;
}

extern "C" int32_t SetDisplayProperty(uint32_t p0, uint32_t p1, uint64_t p2)
{
    (void)p0;
    (void)p1;
    (void)p2;
    return DBY_OK;
}

extern "C" int32_t SetDisplayClientCrop(uint32_t p0, const IRect *p1)
{
    (void)p0;
    if (p1 == nullptr) {
        return DBY_PARAM_ERR;
    }
    g_clientCrop = *p1;
    return DBY_OK;
}

extern "C" int32_t SetDisplayClientBuffer(uint32_t p0, const BufferHandle *p1, int32_t p2)
{
    (void)p0;
    if (p1 == nullptr || p1->fd < 0) {
        return DBY_PARAM_ERR;
    }
    constexpr int dupCloseOnExec = 1030;
    int bufferFd = dby_syscall6(DBY_SYS_fcntl, p1->fd, dupCloseOnExec, 0, 0, 0, 0);
    if (bufferFd < 0) return DBY_NOT_SUPPORT;
    int fenceFd = -1;
    if (p2 >= 0) {
        fenceFd = dby_syscall6(DBY_SYS_fcntl, p2, dupCloseOnExec, 0, 0, 0, 0);
        if (fenceFd < 0) {
            dby_close(bufferFd);
            return DBY_NOT_SUPPORT;
        }
    }
    if (g_hasClient && g_client.fd >= 0) {
        dby_close(g_client.fd);
    }
    g_client = *p1;
    g_client.fd = bufferFd;
    g_hasClient = true;
    Trace("CLIENT_BUFFER", (uint64_t)g_client.width, (uint64_t)g_client.height,
          (uint64_t)g_client.format, (uint64_t)g_client.stride,
          (uint64_t)g_client.size, (uint64_t)p2);
    if (g_clientFence >= 0) dby_close(g_clientFence);
    g_clientFence = fenceFd;
    return DBY_OK;
}

extern "C" int32_t SetDisplayClientDamage(uint32_t p0, void *p1)
{
    (void)p0;
    (void)p1;
    return DBY_OK;
}

extern "C" int32_t SetDisplayVsyncEnabled(uint32_t p0, bool p1)
{
    (void)p0;
    __atomic_store_n(&g_vsyncEnabled, p1, __ATOMIC_RELEASE);
    Trace("VSYNC_ENABLED", p0, p1, g_vblankCb != nullptr, 0, 0, 0);
    StartSoftVsync();
    return DBY_OK;
}

extern "C" int32_t RegDisplayVBlankCallback(uint32_t p0, void *p1, void *p2)
{
    (void)p0;
    __atomic_store_n(&g_vblankData, p2, __ATOMIC_RELEASE);
    __atomic_store_n(&g_vblankCb, (void (*)(uint32_t, uint64_t, void *))p1, __ATOMIC_RELEASE);
    Trace("REG_VBLANK", p0, p1 != nullptr, g_vsyncEnabled, 0, 0, 0);
    StartSoftVsync();
    return DBY_OK;
}

extern "C" int32_t GetDisplayReleaseFence(uint32_t p0, void *p1, void *p2)
{
    (void)p0;
    if (p1 != nullptr) {
        uint32_t layerId = 0;
        AbiVectorPush<uint32_t>((Vec3 *)p1, layerId);
    }
    if (p2 != nullptr) {
        int32_t f = -1;
        AbiVectorPush<int32_t>((Vec3 *)p2, f);
    }
    return DBY_OK;
}

extern "C" int32_t Commit(uint32_t p0, int32_t *p1)
{
    (void)p0;
#ifdef DBY_NO_PANEL_COMMIT
    if (p1) *p1 = -1;
    Trace("PANEL_COMMIT_DEFERRED", g_hasClient, g_client.fd, g_client.width,
        g_client.height, g_client.format, 0);
    return DBY_NOT_SUPPORT;
#endif
    if (p1 != nullptr) *p1 = -1;
    Trace("COMMIT_BEGIN", g_inited, g_hasClient, (uint64_t)g_client.fd,
          (uint64_t)g_client.width, (uint64_t)g_client.height,
          (uint64_t)g_client.format);
    if (g_clientFence >= 0) {
        struct { int fd; short events; short revents; } fence = {g_clientFence, 1, 0};
        long timeout[] = {0, 50000000};
        long ready = dby_syscall6(73, reinterpret_cast<long>(&fence), 1,
                                  reinterpret_cast<long>(timeout), 0, 0, 0);
        if (ready != 1 || !(fence.revents & 1) || (fence.revents & 0x38)) {
            return DBY_NOT_SUPPORT;
        }
        dby_close(g_clientFence);
        g_clientFence = -1;
    }
    if (!g_inited) {
        InitDisplay();
    }
    bool ok = false;
    if (g_inited && g_hasClient) {
        BufferHandle *buf = &g_client;
        bool valid = buf->fd >= 0 && buf->width == (int32_t)dby_drm_width() &&
            buf->height == (int32_t)dby_drm_height() &&
            (buf->format == DBY_PIXEL_FMT_RGBA_8888 || buf->format == DBY_PIXEL_FMT_RGBX_8888 ||
             buf->format == DBY_PIXEL_FMT_BGRA_8888 || buf->format == DBY_PIXEL_FMT_BGRX_8888) &&
            buf->width > 0 && buf->height > 0 && buf->size > 0 &&
            int64_t(buf->stride) >= int64_t(buf->width) * 4 &&
            uint64_t(buf->stride) * buf->height <= uint64_t(buf->size);
        int masterRc = valid ? dby_drm_set_master() : -1;
        if (valid && masterRc == 0) {
            Trace("SET_MASTER", (uint64_t)(int64_t)masterRc, 0, 0, 0, 0, 0);
            uint32_t fb = 0;
            uint32_t fmt = dby_oh_format_to_drm(buf->format);
            uint32_t pitch = (uint32_t)buf->stride;
            int fbRc = dby_drm_add_fb_fd(buf->fd, (uint32_t)buf->width,
                                         (uint32_t)buf->height, pitch, fmt, &fb);
            Trace("ADDFB", (uint64_t)(int64_t)fbRc, fb, fmt, pitch,
                  (uint64_t)buf->size, 0);
            if (fbRc == 0) {
                int presentRc = dby_drm_present_split(fb, fmt);
                Trace("PRESENT", (uint64_t)(int64_t)presentRc, fb, fmt, 0, 0, 0);
                ok = presentRc == 0;
                if (ok) {
                    if (g_scanoutFb) dby_drm_remove_fb(g_scanoutFb);
                    g_scanoutFb = fb;
                } else {
                    dby_drm_remove_fb(fb);
                }
            }
        }
        if (ok) {
            if (g_vsyncEnabled && g_vblankCb != nullptr) {
                g_vblankCb(0, NowNs(), g_vblankData);
            }
        }
    }
    Trace("COMMIT_END", ok, g_scanoutFb, 0, 0, 0, 0);
    return ok ? DBY_OK : DBY_NOT_SUPPORT;
}

/* H7's display composer impl calls the VDI with
 *   CreateLayer(uint32_t display, const LayerInfo&, uint32_t zorder, uint32_t& layerId)
 * so the zorder argument sits between the info and the out-parameter. */
extern "C" int32_t CreateLayer(uint32_t p0, const LayerInfo *p1, uint32_t p2,
                               uint32_t *p3)
{
    (void)p0;
    if (p1 == nullptr || p3 == nullptr) {
        return DBY_PARAM_ERR;
    }
    for (size_t i = 0; i < sizeof(g_layers) / sizeof(g_layers[0]); i++) {
        if (!g_layers[i].used) {
            memzero(&g_layers[i], sizeof(g_layers[i]));
            g_layers[i].used = 1;
            g_layers[i].id = g_nextLayerId++;
            g_layers[i].info = *p1;
            g_layers[i].zorder = p2;
            *p3 = g_layers[i].id;
            Trace("CREATE_LAYER", g_layers[i].id, (uint64_t)p1->width,
                  (uint64_t)p1->height, (uint64_t)p1->pixFormat, (uint64_t)p2, 0);
            return DBY_OK;
        }
    }
    return DBY_NOT_SUPPORT;
}

extern "C" int32_t DestroyLayer(uint32_t p0, uint32_t p1)
{
    (void)p0;
    DbyLayer *l = FindLayer(p1);
    if (l == nullptr) {
        return DBY_PARAM_ERR;
    }
    if (l->hasBuf && l->buf.fd >= 0) {
        dby_close(l->buf.fd);
    }
    memzero(l, sizeof(*l));
    return DBY_OK;
}

extern "C" int32_t PrepareDisplayLayers(uint32_t p0, bool *p1)
{
    (void)p0;
    if (p1 == nullptr) {
        return DBY_PARAM_ERR;
    }
    *p1 = true;
    uint32_t used = 0;
    for (size_t i = 0; i < sizeof(g_layers) / sizeof(g_layers[0]); ++i) {
        used += g_layers[i].used != 0;
    }
    Trace("PREPARE", used, g_hasClient, 0, 0, 0, 0);
    return DBY_OK;
}

extern "C" int32_t SetLayerAlpha(uint32_t p0, uint32_t p1, const LayerAlpha *p2)
{
    (void)p0;
    DbyLayer *l = FindLayer(p1);
    if (l == nullptr || p2 == nullptr) {
        return DBY_PARAM_ERR;
    }
    l->alpha = *p2;
    return DBY_OK;
}

extern "C" int32_t SetLayerRegion(uint32_t p0, uint32_t p1, const IRect *p2)
{
    (void)p0;
    DbyLayer *l = FindLayer(p1);
    if (l == nullptr || p2 == nullptr) {
        return DBY_PARAM_ERR;
    }
    l->region = *p2;
    return DBY_OK;
}

extern "C" int32_t SetLayerCrop(uint32_t p0, uint32_t p1, const IRect *p2)
{
    (void)p0;
    DbyLayer *l = FindLayer(p1);
    if (l == nullptr || p2 == nullptr) {
        return DBY_PARAM_ERR;
    }
    l->crop = *p2;
    return DBY_OK;
}

extern "C" int32_t SetLayerZorder(uint32_t p0, uint32_t p1, uint32_t p2)
{
    (void)p0;
    DbyLayer *l = FindLayer(p1);
    if (l == nullptr) {
        return DBY_PARAM_ERR;
    }
    l->zorder = p2;
    return DBY_OK;
}

extern "C" int32_t SetLayerPreMulti(uint32_t p0, uint32_t p1, bool p2)
{
    (void)p0;
    DbyLayer *l = FindLayer(p1);
    if (l == nullptr) {
        return DBY_PARAM_ERR;
    }
    l->preMul = p2;
    return DBY_OK;
}

extern "C" int32_t SetLayerTransformMode(uint32_t p0, uint32_t p1, TransformType p2)
{
    (void)p0;
    DbyLayer *l = FindLayer(p1);
    if (l == nullptr) {
        return DBY_PARAM_ERR;
    }
    l->transform = p2;
    return DBY_OK;
}

extern "C" int32_t SetLayerDirtyRegion(uint32_t p0, uint32_t p1, void *p2)
{
    (void)p0;
    (void)p1;
    (void)p2;
    return DBY_OK;
}

extern "C" int32_t SetLayerVisibleRegion(uint32_t p0, uint32_t p1, void *p2)
{
    (void)p0;
    DbyLayer *l = FindLayer(p1);
    if (l == nullptr) {
        return DBY_PARAM_ERR;
    }
    (void)p2;
    l->visible.x = 0;
    l->visible.y = 0;
    l->visible.w = l->info.width;
    l->visible.h = l->info.height;
    return DBY_OK;
}

/* H7 calls
 *   SetLayerBuffer(uint32_t display, uint32_t layer, const BufferHandle*, uint32_t fenceFd,
 *                  int32_t usage, const std::vector<uint32_t>& damages) */
extern "C" int32_t SetLayerBuffer(uint32_t p0, uint32_t p1, const BufferHandle *p2,
                                  uint32_t p3, int32_t p4, void *p5)
{
    (void)p0;
    (void)p4;
    (void)p5;
    DbyLayer *l = FindLayer(p1);
    if (l == nullptr || p2 == nullptr) {
        return DBY_PARAM_ERR;
    }
    if (l->hasBuf && l->buf.fd >= 0) {
        dby_close(l->buf.fd);
    }
    l->buf = *p2;
    l->hasBuf = true;
    Trace("LAYER_BUFFER", p1, (uint64_t)p2->width, (uint64_t)p2->height,
          (uint64_t)p2->format, (uint64_t)p2->stride, (uint64_t)p3);
    if (p3 != 0xffffffffu && (int32_t)p3 >= 0) {
        dby_close((int)p3);
    }
    return DBY_OK;
}

extern "C" int32_t SetLayerCompositionType(uint32_t p0, uint32_t p1, CompositionType p2)
{
    (void)p0;
    DbyLayer *l = FindLayer(p1);
    if (l == nullptr) {
        return DBY_PARAM_ERR;
    }
    l->comp = p2;
    return DBY_OK;
}

extern "C" int32_t SetLayerBlendType(uint32_t p0, uint32_t p1, BlendType p2)
{
    (void)p0;
    DbyLayer *l = FindLayer(p1);
    if (l == nullptr) {
        return DBY_PARAM_ERR;
    }
    l->blend = p2;
    return DBY_OK;
}

extern "C" int32_t SetLayerMaskInfo(uint32_t p0, uint32_t p1, const MaskInfo p2)
{
    (void)p0;
    DbyLayer *l = FindLayer(p1);
    if (l == nullptr) {
        return DBY_PARAM_ERR;
    }
    l->mask = p2;
    return DBY_OK;
}

extern "C" int32_t SetLayerColor(uint32_t p0, uint32_t p1, const LayerColor *p2)
{
    (void)p0;
    DbyLayer *l = FindLayer(p1);
    if (l == nullptr || p2 == nullptr) {
        return DBY_PARAM_ERR;
    }
    l->color = *p2;
    return DBY_OK;
}

extern "C" int32_t RegSeamlessChangeCallback(void *p0, void *p1)
{
    g_seamlessCb = (void (*)(uint32_t, void *))p0;
    g_seamlessData = p1;
    return DBY_OK;
}

extern "C" int32_t GetDisplayVBlankPeriod(uint32_t p0, uint64_t *p1)
{
    (void)p0;
    if (p1 == nullptr) {
        return DBY_PARAM_ERR;
    }
    uint32_t hz = dby_drm_refresh() ? dby_drm_refresh() : 60;
    *p1 = 1000000000ull / hz;
    return DBY_OK;
}

extern "C" int32_t RegRefreshCallback(void *p0, void *p1)
{
    g_refreshCb = (void (*)(uint32_t, void *))p0;
    g_refreshData = p1;
    return DBY_OK;
}

extern "C" int32_t GetDisplaySupportedColorGamuts(uint32_t p0, void *p1)
{
    (void)p0;
    (void)p1;
    return DBY_OK;
}

extern "C" int32_t GetHDRCapabilityInfos(uint32_t p0, HDRCapability *p1)
{
    (void)p0;
    if (p1 == nullptr) {
        return DBY_PARAM_ERR;
    }
    memzero(p1, sizeof(*p1));
    return DBY_OK;
}

extern "C" int32_t RegDisplayVBlankIdleCallback(void *p0, void *p1)
{
    g_vblankIdleCb = (void (*)(uint32_t, void *))p0;
    g_vblankIdleData = p1;
    return DBY_OK;
}

namespace {
void *g_hwcEventCallback = nullptr;
void *g_hwcEventData = nullptr;
}

extern "C" int32_t RegHwcEventCallback(void *callback, void *data)
{
    g_hwcEventCallback = callback;
    g_hwcEventData = data;
    return DBY_OK;
}

extern "C" int32_t SetDisplayConstraint(uint32_t p0, uint64_t p1, uint64_t p2, uint32_t p3)
{
    (void)p0;
    (void)p1;
    (void)p2;
    (void)p3;
    return DBY_OK;
}

extern "C" int32_t GetDisplayCompChange(uint32_t p0, void *p1, void *p2)
{
    (void)p0;
    if (p1 == nullptr || p2 == nullptr) {
        return DBY_PARAM_ERR;
    }
    constexpr int32_t clientComposition = 0;
    for (const auto &layer : g_layers) {
        if (layer.used) {
            AbiVectorPush<uint32_t>((Vec3 *)p1, layer.id);
            AbiVectorPush<int32_t>((Vec3 *)p2, clientComposition);
        }
    }
    return DBY_OK;
}

extern "C" int32_t GetSupportedLayerPerFrameParameterKey(void *p0)
{
    (void)p0;
    return DBY_OK;
}

extern "C" int32_t SetLayerPerFrameParameter(uint32_t p0, uint32_t p1, void *p2, void *p3)
{
    (void)p0;
    (void)p1;
    (void)p2;
    (void)p3;
    return DBY_OK;
}

#include "composer_stubs.inc"

