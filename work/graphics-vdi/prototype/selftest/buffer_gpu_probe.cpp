/* Offscreen check: display VDI allocation -> Mesa/KGSL EGLImage -> CPU readback. */
#include "drm_uapi.h"
#include "syscalls.h"

extern "C" {
int printf(const char *, ...);
int puts(const char *);
char *getenv(const char *);
void *memset(void *, int, size_t);
void *dlopen(const char *, int);
void *dlsym(void *, const char *);
char *dlerror(void);
int __libc_start_main(int (*)(int, char **, char **), int, char **, void *, void *, void *);
}

using Handle = void *;
using Bool = unsigned;
struct AllocInfo {
    uint32_t width, height;
    uint64_t usage;
    uint32_t format, expectedSize;
};

static int check_buffer(BufferHandle *buffer, Handle display, void *(*get_proc)(const char *), int width, int height)
{
    printf("VDI_ALLOC width=%d height=%d stride=%d size=%d format=%d fd=%d\n",
           buffer->width, buffer->height, buffer->stride, buffer->size, buffer->format, buffer->fd);
    if (buffer->fd < 0 || buffer->width != width || buffer->height != height ||
        buffer->stride < width * 4 || buffer->size < (int64_t)buffer->stride * height)
        return 11;

    // A separate file description models the display-side PRIME import.
    // ADDFB2 registers metadata only; no modeset nor commit is issued.
    const int drm = dby_open("/dev/dri/card0", DBY_O_RDWR | DBY_O_CLOEXEC, 0);
    if (drm < 0)
        return 16;
    dby_drm_prime_handle prime{};
    prime.fd = buffer->fd;
    const int imported = dby_ioctl(drm, DBY_DRM_IOCTL_PRIME_FD_TO_HANDLE, &prime);
    dby_drm_mode_fb_cmd2 fb{};
    fb.width = width;
    fb.height = height;
    fb.pixel_format = DBY_DRM_FORMAT_ABGR8888;
    fb.handles[0] = prime.handle;
    fb.pitches[0] = buffer->stride;
    const int registered = imported == 0 ? dby_ioctl(drm, DBY_DRM_IOCTL_MODE_ADDFB2, &fb) : imported;
    const int removed = registered == 0 ? dby_ioctl(drm, DBY_DRM_IOWR(0xAF, uint32_t), &fb.fb_id) : registered;
    dby_close(drm);
    printf("DRM_IMPORT prime=%d addfb2=%d rmfb=%d\n", imported, registered, removed);

    #define GL(name, result, args) auto name = reinterpret_cast<result (*) args>(get_proc(#name)); if (!name) return 12
    GL(eglCreateImageKHR, Handle, (Handle, Handle, unsigned, Handle, const int *));
    GL(eglDestroyImageKHR, Bool, (Handle, Handle));
    GL(eglGetError, int, ());
    GL(glGenTextures, void, (int, unsigned *));
    GL(glBindTexture, void, (unsigned, unsigned));
    GL(glEGLImageTargetTexture2DOES, void, (unsigned, Handle));
    GL(glDeleteTextures, void, (int, const unsigned *));
    GL(glGenFramebuffers, void, (int, unsigned *));
    GL(glBindFramebuffer, void, (unsigned, unsigned));
    GL(glFramebufferTexture2D, void, (unsigned, unsigned, unsigned, unsigned, int));
    GL(glCheckFramebufferStatus, unsigned, (unsigned));
    GL(glDeleteFramebuffers, void, (int, const unsigned *));
    GL(glClearColor, void, (float, float, float, float));
    GL(glClear, void, (unsigned));
    GL(glFinish, void, ());
    GL(glReadPixels, void, (int, int, int, int, unsigned, unsigned, void *));
    GL(glGetError, unsigned, ());
    #undef GL
    constexpr unsigned long sync_ioctl = 0x40086200;
    if (getenv("DBY_PREFAULT") != nullptr) {
        void *map = dby_mmap(nullptr, buffer->size, DBY_PROT_READ | DBY_PROT_WRITE,
                             DBY_MAP_SHARED, buffer->fd, 0);
        if (!map)
            return 18;
        uint64_t flags = 2; // DMA_BUF_SYNC_START | WRITE
        const int start = dby_ioctl(buffer->fd, sync_ioctl, &flags);
        if (start == 0)
            memset(map, 0, buffer->size);
        flags = 6; // DMA_BUF_SYNC_END | WRITE
        const int end = start == 0 ? dby_ioctl(buffer->fd, sync_ioctl, &flags) : start;
        dby_munmap(map, buffer->size);
        printf("DMA_PREFAULT sync=%d/%d\n", start, end);
        if (start || end)
            return 19;
    }
    const int attributes[] = {0x3057, width, 0x3056, height, 0x3271, DBY_DRM_FORMAT_ABGR8888,
                              0x3272, buffer->fd, 0x3273, 0, 0x3274, buffer->stride, 0x3038};
    Handle image = eglCreateImageKHR(display, nullptr, 0x3270, nullptr, attributes);
    if (!image) {
        printf("EGL_IMPORT error=0x%x\n", eglGetError());
        return 13;
    }
    unsigned texture = 0, framebuffer = 0;
    glGenTextures(1, &texture);
    glBindTexture(0x0de1, texture);
    glEGLImageTargetTexture2DOES(0x0de1, image);
    glGenFramebuffers(1, &framebuffer);
    glBindFramebuffer(0x8d40, framebuffer);
    glFramebufferTexture2D(0x8d40, 0x8ce0, 0x0de1, texture, 0);
    const unsigned fb_status = glCheckFramebufferStatus(0x8d40);
    const unsigned import_error = glGetError();
    printf("EGL_IMPORT framebuffer=0x%x gl=0x%x\n", fb_status, import_error);
    int result = 14;
    auto *map = (unsigned char *)dby_mmap(nullptr, buffer->size, DBY_PROT_READ, DBY_MAP_SHARED, buffer->fd, 0);
    const size_t readback_size = (size_t)width * height * 4;
    auto *readback = (unsigned char *)dby_mmap(nullptr, readback_size, DBY_PROT_READ | DBY_PROT_WRITE,
                                             DBY_MAP_PRIVATE | 0x20 /* MAP_ANONYMOUS */, -1, 0);
    if (fb_status == 0x8cd5 && import_error == 0 && map != nullptr && readback != nullptr) {
        result = 0;
        for (int frame = 0; frame < 2; ++frame) {
            glClearColor((float)(1 - frame), (float)frame, 0.f, 1.f);
            glClear(0x4000);
            glFinish();
            glReadPixels(0, 0, width, height, 0x1908, 0x1401, readback);
            const unsigned char *gpu = readback + readback_size - 4;
            unsigned gpu_bad = 0;
            for (size_t offset = 0; offset < readback_size; offset += 4) {
                const unsigned char *p = readback + offset;
                gpu_bad += p[0] != (1 - frame) * 255 || p[1] != frame * 255 ||
                           p[2] != 0 || p[3] != 255;
            }
            uint64_t flags = 1; // DMA_BUF_SYNC_START | READ
            const int start = dby_ioctl(buffer->fd, sync_ioctl, &flags);
            unsigned bad = 0;
            if (start == 0) {
                for (int y = 0; y < height; ++y) {
                    const unsigned char *row = map + (size_t)y * buffer->stride;
                    for (int x = 0; x < width; ++x) {
                        const unsigned char *p = row + x * 4;
                        bad += p[0] != (1 - frame) * 255 || p[1] != frame * 255 ||
                               p[2] != 0 || p[3] != 255;
                    }
                }
            }
            flags = 5; // DMA_BUF_SYNC_END | READ
            const int end = start == 0 ? dby_ioctl(buffer->fd, sync_ioctl, &flags) : start;
            unsigned err = glGetError();
            printf("GPU_WRITE frame=%d gpu=%u,%u,%u,%u gpu_mismatch=%u cpu_mismatch=%u compared=%d sync=%d/%d gl=0x%x\n",
                   frame, gpu[0], gpu[1], gpu[2], gpu[3], gpu_bad, bad, start == 0 ? width * height : 0,
                   start, end, err);
            if (start || end || err || bad || gpu_bad || gpu[0] != (1 - frame) * 255 ||
                gpu[1] != frame * 255 || gpu[2] || gpu[3] != 255)
                result = 15;
        }
    } else if (map == nullptr) {
        puts("DMA_BUF_MMAP failed");
    }
    if (map != nullptr)
        dby_munmap(map, buffer->size);
    if (readback != nullptr)
        dby_munmap(readback, readback_size);
    glBindFramebuffer(0x8d40, 0);
    glDeleteFramebuffers(1, &framebuffer);
    glDeleteTextures(1, &texture);
    eglDestroyImageKHR(display, image);
    return result != 0 ? result : ((imported || registered || removed) ? 17 : 0);
}

static int test_vdi(Handle display, void *(*get_proc)(const char *))
{
    void *library = dlopen("/dby-buffer-vdi.so", 2);
    if (!library) {
        printf("VDI_LOAD %s\n", dlerror());
        return 2;
    }
    auto create = reinterpret_cast<void *(*)()>(dlsym(library, "CreateDisplayBufferVdi"));
    void *vdi = create ? create() : nullptr;
    if (!vdi)
        return 7;
    // Itanium ABI: complete/deleting destructor, AllocMem, FreeMem.
    auto **vtable = *reinterpret_cast<void ***>(vdi);
    auto alloc = reinterpret_cast<int (*)(void *, const AllocInfo &, BufferHandle *&)>(vtable[2]);
    auto release = reinterpret_cast<void (*)(void *, const BufferHandle &)>(vtable[3]);
    int result = 0;
    const int widths[] = {64, 1600};
    for (int width : widths) {
        int height = width == 64 ? 64 : 2560;
        const AllocInfo args{(uint32_t)width, (uint32_t)height, 0, DBY_PIXEL_FMT_RGBA_8888, 0};
        BufferHandle *buffer = nullptr;
        int status = alloc(vdi, args, buffer);
        printf("VDI_ALLOC result=%d requested=%dx%d\n", status, width, height);
        int tested = status == 0 && buffer ? check_buffer(buffer, display, get_proc, width, height) : 10;
        if (buffer)
            release(vdi, *buffer);
        if (tested != 0)
            result = tested;
    }
    return result;
}

static int test_donor_allocator(Handle display, void *(*get_proc)(const char *))
{
    void *library = dlopen("liballocator_service_1.0.z.so", 2);
    if (!library) {
        printf("DONOR_ALLOCATOR_LOAD %s\n", dlerror());
        return 20;
    }
    auto create = reinterpret_cast<void *(*)()>(dlsym(library, "AllocatorImplGetInstance"));
    auto destroy = reinterpret_cast<void (*)(void *)>(dlsym(library,
        "_ZN4OHOS3HDI7Display6Buffer4V1_016AllocatorServiceD0Ev"));
    auto alloc = reinterpret_cast<int (*)(void *, const AllocInfo &, void *&)>(dlsym(library,
        "_ZN4OHOS3HDI7Display6Buffer4V1_016AllocatorService8AllocMemERKNS3_9AllocInfoERNS_4sptrINS0_4Base12NativeBufferEEE"));
    auto handle = reinterpret_cast<BufferHandle *(*)(void *)>(dlsym(library,
        "_ZN4OHOS3HDI4Base12NativeBuffer15GetBufferHandleEv"));
    auto dec = reinterpret_cast<void (*)(void *, const void *)>(dlsym(library,
        "_ZN4OHOS7RefBase12DecStrongRefEPKv"));
    if (!create || !destroy || !alloc || !handle || !dec) {
        printf("DONOR_ALLOCATOR_SYMBOL %s\n", dlerror());
        return 21;
    }
    void *allocator = create();
    if (!allocator)
        return 22;
    int result = 0;
    const int widths[] = {64, 1600};
    for (int width : widths) {
        int height = width == 64 ? 64 : 2560;
        const AllocInfo args{(uint32_t)width, (uint32_t)height, 0, DBY_PIXEL_FMT_RGBA_8888, 0};
        void *native_buffer = nullptr;
        const int status = alloc(allocator, args, native_buffer);
        BufferHandle *buffer = status == 0 && native_buffer ? handle(native_buffer) : nullptr;
        printf("DONOR_ALLOC result=%d requested=%dx%d native=%d handle=%d\n", status, width, height,
               native_buffer != nullptr, buffer != nullptr);
        const int tested = buffer ? check_buffer(buffer, display, get_proc, width, height) : 23;
        if (native_buffer) {
            // The donor AllocMem uses the output sptr's address as reference ID.
            auto *vtable = *reinterpret_cast<intptr_t **>(native_buffer);
            dec(static_cast<char *>(native_buffer) + vtable[-3], &native_buffer);
        }
        if (tested != 0)
            result = tested;
    }
    destroy(allocator);
    return result;
}

static int run(int, char **, char **)
{
    void *egl = dlopen("/vendor/lib64/chipsetsdk/libEGL_impl.so", 2 | 256);
    if (!egl) {
        printf("EGL_LOAD %s\n", dlerror());
        return 1;
    }
    #define EGL(name, result, args) auto name = reinterpret_cast<result (*) args>(dlsym(egl, #name)); if (!name) return 3
    EGL(eglGetDisplay, Handle, (Handle));
    EGL(eglInitialize, Bool, (Handle, int *, int *));
    EGL(eglChooseConfig, Bool, (Handle, const int *, Handle *, int, int *));
    EGL(eglBindAPI, Bool, (unsigned));
    EGL(eglCreateContext, Handle, (Handle, Handle, Handle, const int *));
    EGL(eglCreatePbufferSurface, Handle, (Handle, Handle, const int *));
    EGL(eglMakeCurrent, Bool, (Handle, Handle, Handle, Handle));
    EGL(eglGetProcAddress, void *, (const char *));
    EGL(eglDestroyContext, Bool, (Handle, Handle));
    EGL(eglDestroySurface, Bool, (Handle, Handle));
    EGL(eglTerminate, Bool, (Handle));
    #undef EGL
    Handle display = eglGetDisplay(nullptr);
    int major = 0, minor = 0;
    if (!eglInitialize(display, &major, &minor))
        return 4;
    const int attributes[] = {0x3033, 1, 0x3040, 4, 0x3024, 8, 0x3023, 8, 0x3022, 8, 0x3021, 8, 0x3038};
    Handle config = nullptr;
    int count = 0;
    if (!eglChooseConfig(display, attributes, &config, 1, &count) || count == 0 || !eglBindAPI(0x30a0))
        return 5;
    const int context_attrs[] = {0x3098, 2, 0x3038};
    const int surface_attrs[] = {0x3057, 16, 0x3056, 16, 0x3038};
    Handle context = eglCreateContext(display, config, nullptr, context_attrs);
    Handle surface = eglCreatePbufferSurface(display, config, surface_attrs);
    if (!context || !surface || !eglMakeCurrent(display, surface, surface, context))
        return 6;
    auto get_string = reinterpret_cast<const char *(*)(unsigned)>(eglGetProcAddress("glGetString"));
    printf("EGL=%d.%d renderer=%s\n", major, minor, get_string ? get_string(0x1f01) : "unavailable");
    const bool donor = getenv("DBY_DONOR_ALLOCATOR") != nullptr;
    const int result = donor ? test_donor_allocator(display, eglGetProcAddress) : test_vdi(display, eglGetProcAddress);
    eglMakeCurrent(display, nullptr, nullptr, nullptr);
    eglDestroySurface(display, surface);
    eglDestroyContext(display, context);
    eglTerminate(display);
    printf("BUFFER_GPU_RESULT donor=%d result=%d\n", donor, result);
    return result;
}

extern "C" void runtime_start(unsigned long *stack)
{
    __libc_start_main(run, stack[0], (char **)(stack + 1), nullptr, nullptr, nullptr);
    __builtin_trap();
}