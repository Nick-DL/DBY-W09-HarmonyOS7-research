/* Present a solid colour through the H7 display composer HDI client
 * (IDisplayComposerInterface).  Slot indices were resolved from the impl lib's
 * .gnu_debugdata symbols:
 *   26 Commit(uint32_t, int32_t&)
 *   35 CreateLayer(uint32_t, LayerInfo const&, uint32_t, uint32_t&)
 *   41 SetLayerZorder(uint32_t, uint32_t, uint32_t)
 *   46 SetLayerBuffer(uint32_t, uint32_t, BufferHandle const*, uint32_t, int32_t,
 *                     std::vector<uint32_t> const&)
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

struct LayerInfo {
    int width;
    int height;
    int type;
    int bpp;
    int pixFormat;
    int pad;
};

extern "C" int printf(const char *, ...);
extern "C" int fflush(void *);
extern "C" void usleep(unsigned int);
extern "C" void *dlopen(const char *, int);
extern "C" void *dlsym(void *, const char *);

typedef int (*CreateLayerFn)(void *, unsigned int, const void *, unsigned int, unsigned int *);
typedef int (*SetLayerBufferFn)(void *, unsigned int, unsigned int, const void *, unsigned int,
                                int, const void *);
typedef int (*SetLayerZorderFn)(void *, unsigned int, unsigned int, unsigned int);
typedef int (*CommitFn)(void *, unsigned int, int *);

static unsigned long slen(const char *text)
{
    unsigned long n = 0;
    while (text[n]) ++n;
    return n;
}

static void line(const char *text)
{
    syscall4(64, 1, (long)text, (long)slen(text), 0);
}

extern "C" void runtime_start(unsigned long *)
{
    line("PRESENT_START\n");
    void *library = dlopen("/lib64/libdisplay_composer_hdi_impl_1.5.z.so", 2);
    if (!library) {
        line("DLOPEN_FAILED\n");
        syscall4(93, 2, 0, 0, 0);
    }
    void *(*get)(int) = (void *(*)(int))dlsym(
        library, "_ZN4OHOS3HDI7Display8Composer4V1_525IDisplayComposerInterface3GetEb");
    void *iface = get ? get(1) : nullptr;
    printf("STEP iface=%p\n", iface);
    fflush(nullptr);
    if (!iface) {
        line("IFACE_NULL\n");
        syscall4(93, 3, 0, 0, 0);
    }
    unsigned long *vtable = *(unsigned long **)iface;
    CreateLayerFn create_layer = (CreateLayerFn)vtable[35];
    SetLayerBufferFn set_buffer = (SetLayerBufferFn)vtable[46];
    SetLayerZorderFn set_zorder = (SetLayerZorderFn)vtable[41];
    CommitFn commit = (CommitFn)vtable[26];

    long drm = syscall4(56, AT_FDCWD, (long)"/dev/dri/card0", O_RDWR, 0);
    struct drm_mode_create_dumb create;
    for (unsigned long i = 0; i < sizeof(create); ++i) ((char *)&create)[i] = 0;
    create.width = 1600;
    create.height = 2560;
    create.bpp = 32;
    long rc = syscall4(29, drm, DRM_IOCTL_MODE_CREATE_DUMB, (long)&create, 0);
    printf("STEP dumb rc=%ld pitch=%u size=%llu\n", rc, create.pitch, create.size);
    fflush(nullptr);
    struct drm_mode_map_dumb map;
    for (unsigned long i = 0; i < sizeof(map); ++i) ((char *)&map)[i] = 0;
    map.handle = create.handle;
    rc = syscall4(29, drm, DRM_IOCTL_MODE_MAP_DUMB, (long)&map, 0);
    unsigned char *pixels = (unsigned char *)syscall6(222, 0, (long)create.size, 3, 1, drm,
                                                     (long)map.offset);
    printf("STEP pixels=%p map_rc=%ld\n", pixels, rc);
    fflush(nullptr);
    if (pixels) {
        for (unsigned long i = 0; i + 3 < create.size; i += 4) {
            pixels[i + 0] = 0x20;
            pixels[i + 1] = 0xc0;
            pixels[i + 2] = 0x40;
            pixels[i + 3] = 0xff;
        }
        line("FILLED\n");
    }

    struct BufferHandle handle;
    for (unsigned long i = 0; i < sizeof(handle); ++i) ((char *)&handle)[i] = 0;
    handle.fd = (int)drm;
    handle.width = 1600;
    handle.height = 2560;
    handle.stride = (int)create.pitch;
    handle.size = (int)create.size;
    handle.format = 3;
    handle.virAddr = pixels;

    struct LayerInfo info;
    for (unsigned long i = 0; i < sizeof(info); ++i) ((char *)&info)[i] = 0;
    info.width = 1600;
    info.height = 2560;
    info.type = 1;
    info.bpp = 32;
    info.pixFormat = 3;

    /* First probe the commit path on its own: it does not need a layer and tells
       us whether the HDI client can reach the VDI at all. */
    {
        int fence_probe = -1;
        int rc_probe = commit(iface, 0, &fence_probe);
        printf("STEP commit_probe ret=%d fence=%d\n", rc_probe, fence_probe);
        fflush(nullptr);
    }

    unsigned int layer = 0;
    int ret = create_layer(iface, 0, &info, 0, &layer);
    printf("STEP create_layer ret=%d layer=%u\n", ret, layer);
    fflush(nullptr);
    if (layer == 0) {
        line("NO_LAYER\n");
        syscall4(93, 4, 0, 0, 0);
    }
    ret = set_zorder(iface, 0, layer, 1);
    printf("STEP zorder ret=%d\n", ret);
    fflush(nullptr);

    unsigned char empty_vector[24];
    for (unsigned long i = 0; i < sizeof(empty_vector); ++i) empty_vector[i] = 0;
    ret = set_buffer(iface, 0, layer, &handle, 0, 0, empty_vector);
    printf("STEP set_buffer ret=%d\n", ret);
    fflush(nullptr);

    int release_fence = -1;
    ret = commit(iface, 0, &release_fence);
    printf("STEP commit ret=%d fence=%d\n", ret, release_fence);
    fflush(nullptr);
    usleep(1500000);
    line("PRESENT_DONE\n");
    syscall4(93, 0, 0, 0, 0);
}