/* First attempt at presenting a frame through the DBY vendor composer client
 * (OHOS::Rosen::HdiDeviceImpl), which talks to the same HWC service Android's
 * composer uses.  A dumb buffer is allocated through /dev/dri/card0, filled and
 * committed as a layer; no DRM master is needed for any of this.
 */
#define AT_FDCWD (-100)
#define O_RDWR 2

static long syscall4(long number, long a1, long a2, long a3, long a4)
{
    register long x8 __asm__("x8") = number;
    register long x0 __asm__("x0") = a1;
    register long x1 __asm__("x1") = a2;
    register long x2 __asm__("x2") = a3;
    register long x3 __asm__("x3") = a4;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3) : "memory");
    return x0;
}

static long syscall6(long number, long a1, long a2, long a3, long a4, long a5, long a6)
{
    register long x8 __asm__("x8") = number;
    register long x0 __asm__("x0") = a1;
    register long x1 __asm__("x1") = a2;
    register long x2 __asm__("x2") = a3;
    register long x3 __asm__("x3") = a4;
    register long x4 __asm__("x4") = a5;
    register long x5 __asm__("x5") = a6;
    __asm__ volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5) : "memory");
    return x0;
}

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

#define DRM_IOCTL_MODE_CREATE_DUMB 0xc02064b2UL
#define DRM_IOCTL_MODE_MAP_DUMB 0xc02064b3UL

/* BufferHandle layout from the project's oh_abi.h. */
struct BufferHandle {
    int fd;
    int width;
    int stride;
    int height;
    int size;
    int format;
    unsigned long long usage;
    void *virAddr;
    unsigned long long phyAddr;
    unsigned int reserveFds;
    unsigned int reserveInts;
    int reserve[1];
};

/* HDI display_composer_type.h LayerInfo layout (inferred from the vendor lib). */
struct GraphicLayerInfo {
    int width;
    int height;
    int type;
    int bpp;
    int pixFormat;
    int pad;
};

struct GraphicLayerBuffer {
    const void *handle;
    int fenceFd;
    int pad;
};

extern "C" void *HdiDeviceGetInstance() asm("_ZN4OHOS5Rosen9HdiDevice11GetInstanceEv");
extern "C" int HdiCreateLayer(void *device, unsigned int display, const void *info,
                              unsigned int zorder, unsigned int *layer)
    asm("_ZN4OHOS5Rosen13HdiDeviceImpl11CreateLayerEjRKNS_16GraphicLayerInfoEjRj");
extern "C" int HdiSetLayerBuffer(void *device, unsigned int display, unsigned int layer,
                                 const void *buffer)
    asm("_ZN4OHOS5Rosen13HdiDeviceImpl14SetLayerBufferEjjRK18GraphicLayerBuffer");
extern "C" int HdiCommit(void *device, unsigned int display, void *fence)
    asm("_ZN4OHOS5Rosen13HdiDeviceImpl6CommitEjRNS_4sptrINS_9SyncFenceEEE");

extern "C" int printf(const char *, ...);
extern "C" int fflush(void *);
extern "C" void usleep(unsigned int);

static unsigned long slen(const char *text)
{
    unsigned long n = 0;
    while (text[n]) ++n;
    return n;
}

static void write_line(const char *text)
{
    syscall4(64 /*write*/, 1, (long)text, (long)slen(text), 0);
}

extern "C" void runtime_start(unsigned long *)
{
    write_line("PROBE_START\n");
    void *device = HdiDeviceGetInstance();
    printf("STEP hdi_device=%p\n", device);
    fflush(nullptr);
    if (!device) {
        write_line("HDI_DEVICE_NULL\n");
        syscall4(93 /*exit*/, 2, 0, 0, 0);
    }

    long drm = syscall4(56 /*openat*/, AT_FDCWD, (long)"/dev/dri/card0", O_RDWR, 0);
    printf("STEP drm_fd=%ld\n", drm);
    fflush(nullptr);
    struct drm_mode_create_dumb create;
    for (unsigned long i = 0; i < sizeof(create); ++i) ((char *)&create)[i] = 0;
    create.width = 1600;
    create.height = 2560;
    create.bpp = 32;
    long rc = syscall4(29 /*ioctl*/, drm, DRM_IOCTL_MODE_CREATE_DUMB, (long)&create, 0);
    printf("STEP dumb rc=%ld handle=%u pitch=%u size=%llu\n", rc, create.handle,
           create.pitch, create.size);
    fflush(nullptr);

    struct drm_mode_map_dumb map;
    for (unsigned long i = 0; i < sizeof(map); ++i) ((char *)&map)[i] = 0;
    map.handle = create.handle;
    rc = syscall4(29, drm, DRM_IOCTL_MODE_MAP_DUMB, (long)&map, 0);
    printf("STEP map rc=%ld offset=%llu\n", rc, map.offset);
    fflush(nullptr);

    unsigned char *pixels = (unsigned char *)syscall6(222 /*mmap*/, 0, (long)create.size,
                                                     3 /*RW*/, 1 /*SHARED*/, drm,
                                                     (long)map.offset);
    printf("STEP pixels=%p\n", pixels);
    fflush(nullptr);
    if (pixels) {
        for (unsigned long i = 0; i + 3 < create.size; i += 4) {
            pixels[i + 0] = 0x00;
            pixels[i + 1] = 0xff;
            pixels[i + 2] = 0x00;
            pixels[i + 3] = 0xff;
        }
        write_line("FILLED_GREEN\n");
    }

    struct BufferHandle handle;
    for (unsigned long i = 0; i < sizeof(handle); ++i) ((char *)&handle)[i] = 0;
    handle.fd = (int)drm;
    handle.width = 1600;
    handle.height = 2560;
    handle.stride = (int)create.pitch;
    handle.size = (int)create.size;
    handle.format = 3;      /* RGBA_8888 */
    handle.virAddr = pixels;

    struct GraphicLayerInfo info;
    for (unsigned long i = 0; i < sizeof(info); ++i) ((char *)&info)[i] = 0;
    info.width = 1600;
    info.height = 2560;
    info.type = 1;          /* GRAPHIC layer */
    info.bpp = 32;
    info.pixFormat = 3;     /* RGBA_8888 */

    unsigned int layer = 0;
    int ret = HdiCreateLayer(device, 0, &info, 0, &layer);
    printf("STEP create_layer ret=%d layer=%u\n", ret, layer);
    fflush(nullptr);

    if (ret == 0 || layer != 0) {
        struct GraphicLayerBuffer layer_buffer;
        for (unsigned long i = 0; i < sizeof(layer_buffer); ++i) ((char *)&layer_buffer)[i] = 0;
        layer_buffer.handle = &handle;
        layer_buffer.fenceFd = -1;
        ret = HdiSetLayerBuffer(device, 0, layer, &layer_buffer);
        printf("STEP set_buffer ret=%d\n", ret);
        fflush(nullptr);

        unsigned long fence[2] = {0, 0};
        ret = HdiCommit(device, 0, fence);
        printf("STEP commit ret=%d\n", ret);
        fflush(nullptr);
        usleep(500000);
        write_line("COMMIT_DONE\n");
    }

    usleep(2000000);
    write_line("HDI_PROBE_DONE\n");
    syscall4(93 /*exit*/, 0, 0, 0, 0);
}