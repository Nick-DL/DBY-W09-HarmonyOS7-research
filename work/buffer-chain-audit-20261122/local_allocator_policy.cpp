/* Scoped compatibility policy for a lab without a remote HDI allocator.
 * Return the real absence immediately; retain the donor's mapper selection and
 * allocation code. A true passthrough request is forwarded unchanged. */
extern "C" void *dlsym(void *, const char *);
extern "C" int printf(const char *, ...);
extern "C" int fflush(void *);
struct AllocatorRef {
    void *pointer;
    AllocatorRef() : pointer(nullptr) {}
    ~AllocatorRef() {} // Nontrivial return has the same x8 ABI as OHOS::sptr.
};
using Get = AllocatorRef (*)(bool);
static AllocatorRef Lookup(bool passthrough, const char *symbol, unsigned &count, int version)
{
    if (passthrough) {
        Get next = reinterpret_cast<Get>(dlsym(reinterpret_cast<void *>(-1L), symbol));
        if (next) return next(passthrough);
    } else {
        ++count;
        if (count == 1 || count == 501) {
            printf("LOCAL_BUFFER_POLICY remote_allocator_absent version=%d attempts=%u\n", version, count);
            fflush(nullptr);
        }
    }
    return AllocatorRef();
}
extern "C" AllocatorRef Get0(bool) asm("_ZN4OHOS3HDI7Display6Buffer4V1_010IAllocator3GetEb");
extern "C" AllocatorRef Get4(bool) asm("_ZN4OHOS3HDI7Display6Buffer4V1_410IAllocator3GetEb");
extern "C" AllocatorRef Get0(bool passthrough)
{
    static unsigned count;
    return Lookup(passthrough, "_ZN4OHOS3HDI7Display6Buffer4V1_010IAllocator3GetEb", count, 0);
}
extern "C" AllocatorRef Get4(bool passthrough)
{
    static unsigned count;
    return Lookup(passthrough, "_ZN4OHOS3HDI7Display6Buffer4V1_410IAllocator3GetEb", count, 4);
}
