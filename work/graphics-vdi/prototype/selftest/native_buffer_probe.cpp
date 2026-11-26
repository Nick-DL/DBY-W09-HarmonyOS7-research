/* Check the WKI application-facing NativeBuffer path in the isolated runtime. */
#include "oh_abi.h"
#include "drm_uapi.h"

extern "C" {
int printf(const char *, ...);
void *dlopen(const char *, int);
void *dlsym(void *, const char *);
char *dlerror(void);
int __libc_start_main(int (*)(int, char **, char **), int, char **, void *, void *, void *);
}

struct NativeBufferConfig {
    int32_t width;
    int32_t height;
    int32_t format;
    int32_t usage;
};

static int run(int, char **, char **)
{
    void *surface = dlopen("libsurface.z.so", 2);
    if (!surface) {
        printf("SURFACE_LOAD %s\n", dlerror());
        return 2;
    }
    auto alloc = reinterpret_cast<void *(*)(const NativeBufferConfig *)>(dlsym(surface, "OH_NativeBuffer_Alloc"));
    auto unref = reinterpret_cast<int (*)(void *)>(dlsym(surface, "OH_NativeBuffer_Unreference"));
    auto get_handle = reinterpret_cast<const BufferHandle *(*)(void *)>(
        dlsym(surface, "OH_NativeBuffer_GetBufferHandle"));
    if (!alloc || !unref || !get_handle) {
        printf("SURFACE_SYMBOL %s\n", dlerror());
        return 3;
    }
    constexpr int cpu_read = 1;
    constexpr int cpu_write = 2;
    constexpr int dma = 8;
    constexpr int gpu_render = 1 << 8;
    const NativeBufferConfig config{64, 64, DBY_PIXEL_FMT_RGBA_8888, cpu_read | cpu_write | dma | gpu_render};
    printf("SURFACE_REQUEST %dx%d format=%d usage=%x\n", config.width, config.height, config.format, config.usage);
    void *buffer = alloc(&config);
    printf("SURFACE_ALLOC valid=%d\n", buffer != nullptr);
    if (!buffer)
        return 4;
    const BufferHandle *handle = get_handle(buffer);
    bool valid = handle && handle->fd >= 0 && handle->width == config.width &&
                 handle->height == config.height && handle->format == config.format;
    if (handle)
        printf("SURFACE_HANDLE fd=%d size=%d stride=%d\n", handle->fd, handle->size, handle->stride);
    int released = unref(buffer);
    printf("SURFACE_UNREF result=%d\n", released);
    return valid && released == 0 ? 0 : 5;
}

extern "C" void runtime_start(unsigned long *stack)
{
    __libc_start_main(run, stack[0], (char **)(stack + 1), nullptr, nullptr, nullptr);
    __builtin_trap();
}
