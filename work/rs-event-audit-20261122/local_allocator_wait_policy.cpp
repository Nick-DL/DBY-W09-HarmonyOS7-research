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

// A remote allocator is absent by construction in this local-only policy.
// Remove only its verified HDI factory polling delays, not real frame timers.
struct DlInfo { const char *file; void *base; const char *symbol; void *address; };
extern "C" int dladdr(const void *, DlInfo *);
static bool contains(const char *s,const char *part)
{
    if(!s)return false;
    for(;*s;++s){unsigned i=0;while(part[i]&&s[i]==part[i])++i;if(!part[i])return true;}
    return false;
}
extern "C" int policy_usleep(unsigned usecs, void *origin, unsigned long original_x20, void *original_fp)
{
    if(usecs==200000) {
        DlInfo info{};
        if(dladdr(origin,&info)&&contains(info.file,"libsamgr_proxy.z.so")&&(unsigned long)origin-(unsigned long)info.base==0x22260) {
            // The donor wrapper saves its SA id in w20 (verified 0x220f8).
            printf("SA_RETRY id=%u caller=%s+22260 fp=%p\n",(unsigned)original_x20,info.file,original_fp);fflush(nullptr);
        }
    }
    if(usecs==10000){
        DlInfo info{};void *caller=origin;
        if(dladdr(caller,&info)&&contains(info.file,"libdisplay_buffer_hdi_impl_v1_4.z.so")){
            unsigned long offset=(unsigned long)caller-(unsigned long)info.base;
            if(offset==0xb578||offset==0xceb4||offset==0xf2f8||offset==0x11b88||offset==0x14ff4){
                static unsigned skipped;
                unsigned count=__atomic_add_fetch(&skipped,1,__ATOMIC_RELAXED);
                if(count==1||count==501||count==1002){
                    printf("LOCAL_BUFFER_POLICY optional_discovery_delay_skipped offset=%lx count=%u\n",offset,count);
                    fflush(nullptr);
                }
                return 0;
            }
        }
    }
    using Sleep=int(*)(unsigned);Sleep next=(Sleep)dlsym((void*)-1L,"usleep");
    return next?next(usecs):-1;
}
