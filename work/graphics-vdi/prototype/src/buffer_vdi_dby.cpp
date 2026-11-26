/*
 * buffer_vdi_dby.cpp - DBY replacement for H7 libdisplay_buffer_vdi_impl.z.so.
 *
 * Exports the same two C entry points the H7 allocator HDI service loads
 * (CreateDisplayBufferVdi / DestroyDisplayBufferVdi) and implements
 * OH's IDisplayBufferVdi vtable (H6/H7 layout) on top of msm DRM dumb buffers
 * + PRIME dma-buf export. The DRM and dma-buf operations use raw syscalls.
 */
#include "oh_abi.h"
#include "drm_uapi.h"
#include "syscalls.h"

/* AllocInfo / VerifyAllocInfo (OH display buffer v1_0, libc++-free ABI) */
struct AllocInfo {
    uint32_t width;
    uint32_t height;
    uint64_t usage;
    uint32_t format;
    uint32_t expectedSize;
} __attribute__((aligned(8)));

struct VerifyAllocInfo {
    uint32_t width;
    uint32_t height;
    uint64_t usage;
    uint32_t format;
} __attribute__((aligned(8)));

/* freestanding placement new (no <new> header) */
inline void *operator new(size_t, void *p) noexcept
{
    return p;
}

namespace {
void memzero(void *p, size_t n)
{
    unsigned char *b = (unsigned char *)p;
    for (size_t i = 0; i < n; i++) {
        b[i] = 0;
    }
}

constexpr int32_t NOT_SUPPORT = -2;

// GEM names and virtual addresses belong to one process/card file. Never use
// reserve[0] or a received virAddr as ownership evidence after IPC transfer.
struct BufferRecord {
    const BufferHandle *owner;
    uint32_t gem;
    void *address;
    size_t length;
    bool allocatedHere;
};
BufferRecord g_records[128]{};
unsigned char g_recordLock = 0;
class RecordLock {
public:
    RecordLock() {
        while (__atomic_test_and_set(&g_recordLock, __ATOMIC_ACQUIRE))
            dby_syscall6(124 /* sched_yield */, 0, 0, 0, 0, 0, 0);
    }
    ~RecordLock() { __atomic_clear(&g_recordLock, __ATOMIC_RELEASE); }
};

class DBYBufferVdi {
public:
    virtual ~DBYBufferVdi() {}
    virtual int32_t AllocMem(const AllocInfo &info, BufferHandle *&handle) const
    {
        static const char marker[] = "VDI_ALLOC_CALLED\n";
        dby_write(2, marker, sizeof(marker) - 1);
        if (handle != nullptr || !SupportsLocalAlloc(info)) {
            return -1;
        }
        RecordLock lock;
        BufferRecord *record = EmptyRecord();
        if (!record) return -1;
        int fd = EnsureFd();
        if (fd < 0) {
            return -1;
        }
        uint32_t bpp = FormatBpp(info.format);
        if (bpp == 0 || info.width == 0 || info.height == 0) {
            return -1;
        }
        struct dby_drm_mode_create_dumb cd;
        memzero(&cd, sizeof(cd));
        cd.width = info.width;
        cd.height = info.height;
        cd.bpp = bpp;
        if (dby_ioctl(fd, DBY_DRM_IOCTL_MODE_CREATE_DUMB, &cd) != 0) {
            return -1;
        }
        struct dby_drm_prime_handle ph{};
        ph.handle = cd.handle;
        ph.flags = DBY_O_CLOEXEC | DBY_O_RDWR;
        ph.fd = -1;
        if (cd.size > 0x7fffffff || cd.pitch > 0x7fffffff ||
            dby_ioctl(fd, DBY_DRM_IOCTL_PRIME_HANDLE_TO_FD, &ph) != 0) {
            DestroyDumb(fd, cd.handle);
            return -1;
        }

        /* DBY lab: mmap on the exported dma-buf fd is denied (EACCES), so map the
           dumb buffer through card0 + MAP_DUMB offset and keep the PRIME fd only
           for sharing with the composer. */
        struct dby_drm_mode_map_dumb md{};
        md.handle = cd.handle;
        if (dby_ioctl(fd, DBY_DRM_IOCTL_MODE_MAP_DUMB, &md) != 0) {
            dby_close(ph.fd);
            DestroyDumb(fd, cd.handle);
            return -1;
        }
        void *addr = dby_mmap(nullptr, (size_t)cd.size, DBY_PROT_READ | DBY_PROT_WRITE,
                              DBY_MAP_SHARED, fd, (long)md.offset);
        if (!addr || !InitializeBuffer(ph.fd, addr, (size_t)cd.size)) {
            if (addr) {
                dby_munmap(addr, (size_t)cd.size);
            }
            dby_close(ph.fd);
            DestroyDumb(fd, cd.handle);
            return -1;
        }

        BufferHandle *h = (BufferHandle *)ABI_ZNwm(sizeof(BufferHandle));
        memzero(h, sizeof(BufferHandle));
        h->fd = ph.fd;
        h->width = (int32_t)info.width;
        h->height = (int32_t)info.height;
        h->stride = (int32_t)cd.pitch;
        h->size = (int32_t)cd.size;
        h->format = (int32_t)info.format;
        h->usage = info.usage;
        h->virAddr = addr;
        h->phyAddr = 0;
        h->reserveFds = 0;
        h->reserveInts = 0;
        /* remember the GEM handle in reserve[0] for FreeMem */
        h->reserveInts = 1;
        h->reserve[0] = (int32_t)cd.handle;
        *record = BufferRecord{h, cd.handle, addr, (size_t)cd.size, true};
        handle = h;
        return 0;
    }
    virtual void FreeMem(const BufferHandle &handle) const
    {
        RecordLock lock;
        BufferRecord *record = FindRecord(handle);
        if (record) {
            ReleaseRecord(*record);
        }
        if (handle.fd >= 0) dby_close(handle.fd);
        ABI_ZdlPv((void *)&handle);
    }
    virtual void *Mmap(const BufferHandle &handle) const
    {
        RecordLock lock;
        BufferRecord *record = FindRecord(handle);
        if (record && record->address) {
            const_cast<BufferHandle &>(handle).virAddr = record->address;
            return record->address;
        }
        if (handle.fd < 0 || handle.size <= 0 || handle.width <= 0 ||
            handle.height <= 0 || handle.width > 4096 || handle.height > 4096 ||
            handle.stride <= 0 || (int64_t)handle.stride * handle.height > handle.size ||
            FormatBpp((uint32_t)handle.format) == 0) return nullptr;
        int fd = EnsureFd();
        if (fd < 0) return nullptr;
        if (!record) {
            record = EmptyRecord();
            if (!record) return nullptr;
            dby_drm_prime_handle prime{};
            prime.fd = handle.fd;
            if (dby_ioctl(fd, DBY_DRM_IOCTL_PRIME_FD_TO_HANDLE, &prime) != 0)
                return nullptr;
            *record = BufferRecord{&handle, prime.handle, nullptr, (size_t)handle.size, false};
        }
        dby_drm_mode_map_dumb map{};
        map.handle = record->gem;
        if (dby_ioctl(fd, DBY_DRM_IOCTL_MODE_MAP_DUMB, &map) != 0) {
            ReleaseRecord(*record);
            return nullptr;
        }
        void *address = dby_mmap(nullptr, (size_t)handle.size,
            DBY_PROT_READ | DBY_PROT_WRITE, DBY_MAP_SHARED, fd, (long)map.offset);
        if (!address) {
            ReleaseRecord(*record);
            return nullptr;
        }
        record->address = address;
        record->length = (size_t)handle.size;
        const_cast<BufferHandle &>(handle).virAddr = address;
        static const char marker[] = "VDI_IMPORTED_MAP_OK\n";
        dby_write(2, marker, sizeof(marker) - 1);
        return address;
    }
    virtual int32_t Unmap(const BufferHandle &handle) const
    {
        RecordLock lock;
        BufferRecord *record = FindRecord(handle);
        if (record && !record->allocatedHere && record->address) {
            int rc = dby_munmap(record->address, record->length);
            if (rc != 0) return rc;
            record->address = nullptr;
            const_cast<BufferHandle &>(handle).virAddr = nullptr;
        }
        // Locally allocated buffers retain their VDI-owned initial mapping
        // until FreeMem, as before. Remap uses the record if the caller clears it.
        return 0;
    }
    virtual int32_t FlushCache(const BufferHandle &handle) const
    {
        (void)handle;
        return 0;
    }
    virtual int32_t InvalidateCache(const BufferHandle &handle) const
    {
        (void)handle;
        return 0;
    }
    virtual int32_t IsSupportedAlloc(const void *infos, void *supporteds) const
    {
        (void)infos;
        (void)supporteds;
        return 0;
    }
    virtual int32_t RegisterBuffer(const BufferHandle &handle) { (void)handle; return 0; }
    virtual int32_t SetMetadata(const BufferHandle &handle, uint32_t key, const void *value)
    {
        (void)handle; (void)key; (void)value; return 0;
    }
    virtual int32_t GetMetadata(const BufferHandle &handle, uint32_t key, void *value)
    {
        (void)handle; (void)key; (void)value; return 0;
    }
    virtual int32_t ListMetadataKeys(const BufferHandle &handle, void *keys)
    {
        (void)handle; (void)keys; return 0;
    }
    virtual int32_t EraseMetadataKey(const BufferHandle &handle, uint32_t key)
    {
        (void)handle; (void)key; return 0;
    }
    virtual int32_t GetImageLayout(const BufferHandle &handle, void *layout) const
    {
        (void)handle; (void)layout; return 0;
    }
    virtual int32_t IsSupportAllocPassthrough(const AllocInfo &info) const
    {
        // The donor mapper uses this capability to select AllocMemPassThrough.
        // A false negative here redirects valid requests to a remote allocator.
        return SupportsLocalAlloc(info) ? 0 : NOT_SUPPORT;
    }
    virtual int32_t ReAllocMem(const AllocInfo &info, const BufferHandle &inHandle, BufferHandle *&outHandle) const
    {
        (void)info; (void)inHandle; (void)outHandle;
        return NOT_SUPPORT;
    }
    virtual int32_t CloneDmaBufferHandle(const BufferHandle &inHandle, BufferHandle *&outHandle) const
    {
        (void)inHandle; (void)outHandle;
        return NOT_SUPPORT;
    }

private:
    static BufferRecord *FindRecord(const BufferHandle &handle)
    {
        for (auto &record : g_records)
            if (record.owner == &handle) return &record;
        return nullptr;
    }
    static BufferRecord *EmptyRecord()
    {
        for (auto &record : g_records)
            if (!record.owner) return &record;
        return nullptr;
    }
    static void ReleaseRecord(BufferRecord &record)
    {
        if (record.address) dby_munmap(record.address, record.length);
        uint32_t gem = record.gem;
        record = BufferRecord{};
        // PRIME imports can return a name already present in the card file.
        // DRM requires each unique GEM name to be closed only once.
        for (const auto &other : g_records)
            if (other.owner && other.gem == gem) return;
        struct { uint32_t handle, pad; } close{gem, 0};
        constexpr unsigned long gemClose = 0x40086409;
        dby_ioctl(EnsureFd(), gemClose, &close);
    }

    static void DestroyDumb(int fd, uint32_t handle)
    {
        struct dby_drm_mode_destroy_dumb destroy{};
        destroy.handle = handle;
        dby_ioctl(fd, DBY_DRM_IOCTL_MODE_DESTROY_DUMB, &destroy);
    }

    static int SyncCpuWrite(int fd, uint64_t flags)
    {
        constexpr unsigned long dma_buf_ioctl_sync = 0x40086200;
        int result;
        do {
            result = dby_ioctl(fd, dma_buf_ioctl_sync, &flags);
        } while (result == -4 /* EINTR */ || result == -11 /* EAGAIN */);
        return result;
    }

    static bool InitializeBuffer(int fd, void *addr, size_t size)
    {
        constexpr uint64_t write = 2;
        constexpr uint64_t end = 4;
        // DBY's MSM GEM exporter needs a synchronized CPU write before the
        // first KGSL import. Fresh pages otherwise produce partial first frames.
        if (SyncCpuWrite(fd, write) != 0) {
            return false;
        }
        memzero(addr, size);
        return SyncCpuWrite(fd, end | write) == 0;
    }

    static bool SupportsLocalAlloc(const AllocInfo &info)
    {
        // Only linear RGB buffers backed by the verified DRM dumb-buffer path.
        // Reject protected, vendor-specific and explicit-size allocations.
        constexpr uint64_t supportedUsage = (1ULL << 0) | (1ULL << 1) |
            (1ULL << 3) | (1ULL << 6) | (1ULL << 8) | (1ULL << 9) |
            (1ULL << 10) | (1ULL << 16);
        return info.width > 0 && info.height > 0 &&
            info.width <= 4096 && info.height <= 4096 &&
            FormatBpp(info.format) != 0 && info.expectedSize == 0 &&
            (info.usage & ~supportedUsage) == 0;
    }

    static uint32_t FormatBpp(uint32_t format)
    {
        switch (format) {
            case DBY_PIXEL_FMT_RGBA_8888:
            case DBY_PIXEL_FMT_RGBX_8888:
            case DBY_PIXEL_FMT_BGRA_8888:
            case DBY_PIXEL_FMT_BGRX_8888:
                return 32;
            case DBY_PIXEL_FMT_RGB_888:
                return 24;
            case DBY_PIXEL_FMT_RGB_565:
                return 16;
            default:
                return 0;
        }
    }
    static int EnsureFd()
    {
        static int s_fd = -1;
        if (s_fd < 0) {
            s_fd = dby_open("/dev/dri/card0", DBY_O_RDWR | DBY_O_CLOEXEC, 0);
        }
        return s_fd;
    }
};

alignas(16) unsigned char g_vdiStorage[sizeof(DBYBufferVdi)];
bool g_vdiInited = false;

DBYBufferVdi *Vdi()
{
    if (!g_vdiInited) {
        new ((void *)g_vdiStorage) DBYBufferVdi();
        g_vdiInited = true;
    }
    return (DBYBufferVdi *)g_vdiStorage;
}

} /* namespace */

extern "C" void *CreateDisplayBufferVdi()
{
    return (void *)Vdi();
}

extern "C" void DestroyDisplayBufferVdi(void *vdi)
{
    (void)vdi;
}




