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
    auto map = reinterpret_cast<int (*)(void *, void **)>(dlsym(surface, "OH_NativeBuffer_Map"));
    auto unmap = reinterpret_cast<int (*)(void *)>(dlsym(surface, "OH_NativeBuffer_Unmap"));
    if (!map || !unmap) return 3;
    const NativeBufferConfig cases[] = {
        {64, 64, DBY_PIXEL_FMT_RGBA_8888, 0x10b},
        {1600, 2560, DBY_PIXEL_FMT_RGBA_8888, 0x10b},
        {64, 64, 0x7fffffff, 0x10b},
        {64, 64, DBY_PIXEL_FMT_RGBA_8888, 0x90b},
    };
    int failures = 0;
    for (unsigned i = 0; i < sizeof(cases)/sizeof(cases[0]); ++i) {
        const NativeBufferConfig &config = cases[i];
        const bool expected = i < 2;
        printf("SURFACE_CASE %u %dx%d format=%d usage=%x expect=%d\n",
               i, config.width, config.height, config.format, config.usage, expected);
        void *buffer = alloc(&config);
        printf("SURFACE_ALLOC case=%u valid=%d\n", i, buffer != nullptr);
        bool valid = (buffer != nullptr) == expected;
        if (buffer) {
            const BufferHandle *handle = get_handle(buffer);
            if (handle) {
                printf("SURFACE_HANDLE case=%u fd=%d size=%d stride=%d format=%d\n",
                       i, handle->fd, handle->size, handle->stride, handle->format);
            }
            valid = valid && handle && handle->fd >= 0 &&
                handle->width == config.width && handle->height == config.height &&
                handle->format == config.format && handle->stride >= config.width*4 &&
                handle->size >= handle->stride*config.height;
            for (int cycle = 0; cycle < 3; ++cycle) {
                void *address = nullptr;
                int rc = map(buffer, &address);
                bool mapping = rc == 0 && address != nullptr;
                if (mapping) {
                    volatile unsigned *pixel = (volatile unsigned *)address;
                    if (cycle && *pixel != 0x11223344u + i) mapping = false;
                    *pixel = 0x11223344u + i;
                }
                int unmapped = mapping ? unmap(buffer) : -1;
                printf("SURFACE_MAP case=%u cycle=%d rc=%d addr=%p unmap=%d pass=%d\n",
                    i, cycle, rc, address, unmapped, mapping && unmapped == 0);
                valid = valid && mapping && unmapped == 0;
            }
            int released = unref(buffer);
            printf("SURFACE_UNREF case=%u result=%d\n", i, released);
            valid = valid && released == 0;
        }
        failures += !valid;
        printf("SURFACE_CASE_RESULT %u pass=%d\n", i, valid);
    }
    printf("SURFACE_MATRIX failures=%d\n", failures);
    return failures ? 5 : 0;
}

extern "C" void runtime_start(unsigned long *stack)
{
    __libc_start_main(run, stack[0], (char **)(stack + 1), nullptr, nullptr, nullptr);
    __builtin_trap();
}
