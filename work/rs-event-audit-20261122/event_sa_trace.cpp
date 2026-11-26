/* Record public watchdog registration parameters; forward unchanged. */
extern "C" void *dlsym(void*,const char*);
extern "C" int printf(const char*,...);
extern "C" int fflush(void*);
extern "C" int getpid();
static void name_of(const void *source,char *out)
{
    const unsigned char *s=(const unsigned char*)source;unsigned long n=0;const char *text=nullptr;
    if(s){if(s[0]&1){n=*(const unsigned long*)(s+8);text=*(const char*const*)(s+16);}else{n=s[0]>>1;text=(const char*)s+1;}}
    if(n>127)n=127;for(unsigned long i=0;i<n;i++)out[i]=text[i];out[n]=0;
}
extern "C" int add_thread(void*,const void*,void*,unsigned long) asm("_ZN4OHOS9HiviewDFX8Watchdog9AddThreadERKNSt3__h12basic_stringIcNS2_11char_traitsIcEENS2_9allocatorIcEEEENS2_10shared_ptrINS_10AppExecFwk12EventHandlerEEEm");
extern "C" int add_thread(void *self,const void *name,void *handler,unsigned long interval)
{
    char label[128];name_of(name,label);printf("WATCHDOG_ADD pid=%d name=%s interval=%lu handler_arg=%p handler=%p\n",getpid(),label,interval,handler,handler?*(void**)handler:nullptr);fflush(nullptr);
    using Fn=int(*)(void*,const void*,void*,unsigned long);Fn next=(Fn)dlsym((void*)-1L,"_ZN4OHOS9HiviewDFX8Watchdog9AddThreadERKNSt3__h12basic_stringIcNS2_11char_traitsIcEENS2_9allocatorIcEEEENS2_10shared_ptrINS_10AppExecFwk12EventHandlerEEEm");
    int rc=next?next(self,name,handler,interval):-1;printf("WATCHDOG_ADD_RESULT name=%s rc=%d\n",label,rc);fflush(nullptr);return rc;
}
extern "C" int add_callback(void*,const void*,void*,void*,unsigned long) asm("_ZN4OHOS9HiviewDFX8Watchdog9AddThreadERKNSt3__h12basic_stringIcNS2_11char_traitsIcEENS2_9allocatorIcEEEENS2_10shared_ptrINS_10AppExecFwk12EventHandlerEEENS2_8functionIFvSA_iEEEm");
extern "C" int add_callback(void *self,const void *name,void *handler,void *callback,unsigned long interval)
{
    char label[128];name_of(name,label);printf("WATCHDOG_ADD_CALLBACK pid=%d name=%s interval=%lu handler=%p\n",getpid(),label,interval,handler?*(void**)handler:nullptr);fflush(nullptr);
    using Fn=int(*)(void*,const void*,void*,void*,unsigned long);Fn next=(Fn)dlsym((void*)-1L,"_ZN4OHOS9HiviewDFX8Watchdog9AddThreadERKNSt3__h12basic_stringIcNS2_11char_traitsIcEENS2_9allocatorIcEEEENS2_10shared_ptrINS_10AppExecFwk12EventHandlerEEENS2_8functionIFvSA_iEEEm");
    return next?next(self,name,handler,callback,interval):-1;
}

extern "C" int clock_gettime(int,void*);
extern "C" long syscall(long,...);
static unsigned long now_ns(){struct{long s,n;}t{};clock_gettime(1,&t);return (unsigned long)t.s*1000000000UL+t.n;}

// Official EventRunner::SetLogger interface. Logger vtable is destructor,
// deleting destructor, Log. The donor SetLogger disassembly verifies the
// libc++ shared_ptr pair {pointer, control}; an empty-owner alias is valid.
namespace std { inline namespace __h { template<class> class char_traits;
template<class> class allocator; template<class,class,class> class basic_string; } }
using H7String=std::__h::basic_string<char,std::__h::char_traits<char>,std::__h::allocator<char>>;
namespace OHOS { namespace AppExecFwk {
class Logger {
public:
    virtual ~Logger() = default;
    virtual void Log(const H7String&) = 0;
    static void operator delete(void*) noexcept {}
};
} }
class DispatchLogger final: public OHOS::AppExecFwk::Logger {
public:
    void *runner=nullptr;
    void Log(const H7String &line) override {
        char message[128];name_of(&line,message);
        printf("EVENT_DISPATCH runner=%p tid=%ld now=%lu text=%s\n",runner,syscall(178),now_ns(),message);fflush(nullptr);
    }
};
static DispatchLogger dispatch_loggers[8];
static void install_logger(void *runner) {
    using Set=void(*)(void*,const void*);
    Set set=(Set)dlsym((void*)-1L,"_ZN4OHOS10AppExecFwk11EventRunner9SetLoggerERKNSt3__h10shared_ptrINS0_6LoggerEEE");
    static unsigned count;
    unsigned index=__atomic_fetch_add(&count,1,__ATOMIC_RELAXED);
    if(!set||index>=8)return;
    dispatch_loggers[index].runner=runner;
    struct {void *pointer,*owner;} alias{&dispatch_loggers[index],nullptr};
    set(runner,&alias);
    printf("EVENT_LOGGER_INSTALLED runner=%p logger=%p\n",runner,alias.pointer);fflush(nullptr);
}
static int queue_empty(void *queue) {
    using Fn=bool(*)(void*);
    Fn fn=(Fn)dlsym((void*)-1L,"_ZN4OHOS10AppExecFwk14EventQueueBase12IsQueueEmptyEv");
    return queue&&fn?int(fn(queue)):-1;
}
extern "C" bool send_event(void*,void*,long,int) asm("_ZN4OHOS10AppExecFwk12EventHandler9SendEventERNSt3__h10unique_ptrINS0_10InnerEventEPFvPS4_EEElNS0_10EventQueue8PriorityE");
extern "C" bool send_event(void *self,void *event,long delay,int priority)
{
    void *object=event?*(void**)event:nullptr;char label[128]{};
    if(object&&*(void**)((char*)object+0x90))name_of((char*)object+0xa0,label);
    void *runner=self?*(void**)((char*)self+0x38):nullptr;void *queue=runner?*(void**)((char*)runner+0x20):nullptr;
    static unsigned count;unsigned sequence=__atomic_add_fetch(&count,1,__ATOMIC_RELAXED);
    bool logged=sequence<400;
    if(logged){printf("EVENT_SEND pid=%d tid=%ld seq=%u handler=%p runner=%p queue=%p event=%p name=%s delay_ms=%ld priority=%d now=%lu\n",getpid(),syscall(178),sequence,self,runner,queue,object,label,delay,priority,now_ns());fflush(nullptr);}
    using Fn=bool(*)(void*,void*,long,int);Fn next=(Fn)dlsym((void*)-1L,"_ZN4OHOS10AppExecFwk12EventHandler9SendEventERNSt3__h10unique_ptrINS0_10InnerEventEPFvPS4_EEElNS0_10EventQueue8PriorityE");
    bool rc=next?next(self,event,delay,priority):false;
    if(logged){printf("EVENT_SEND_RESULT seq=%u result=%d remain=%p\n",sequence,rc,event?*(void**)event:nullptr);if(label[0]=='X')printf("EVENT_QUEUE_AFTER_WATCHDOG queue=%p empty=%d\n",queue,queue_empty(queue));fflush(nullptr);}return rc;
}
extern "C" void distribute(void*,const void*) asm("_ZN4OHOS10AppExecFwk12EventHandler15DistributeEventERKNSt3__h10unique_ptrINS0_10InnerEventEPFvPS4_EEE");
extern "C" void distribute(void *self,const void *event)
{
    void *object=event?*(void*const*)event:nullptr;char label[128]{};if(object&&*(void**)((char*)object+0x90))name_of((char*)object+0xa0,label);
    printf("EVENT_EXEC handler=%p event=%p name=%s tid=%ld now=%lu\n",self,object,label,syscall(178),now_ns());fflush(nullptr);
    using Fn=void(*)(void*,const void*);Fn next=(Fn)dlsym((void*)-1L,"_ZN4OHOS10AppExecFwk12EventHandler15DistributeEventERKNSt3__h10unique_ptrINS0_10InnerEventEPFvPS4_EEE");if(next)next(self,event);
    printf("EVENT_EXEC_DONE handler=%p event=%p name=%s\n",self,object,label);fflush(nullptr);
}

extern "C" int runner_run(void*) asm("_ZN4OHOS10AppExecFwk11EventRunner3RunEv");
extern "C" int runner_run(void *self)
{
    printf("EVENT_RUN pid=%d tid=%ld runner=%p queue=%p impl=%p now=%lu\n",getpid(),syscall(178),self,self?*(void**)((char*)self+0x20):nullptr,self?*(void**)((char*)self+0x30):nullptr,now_ns());fflush(nullptr);
    printf("EVENT_QUEUE_BEFORE_RUN queue=%p empty=%d\n",self?*(void**)((char*)self+0x20):nullptr,queue_empty(self?*(void**)((char*)self+0x20):nullptr));fflush(nullptr);
    install_logger(self);
    using Fn=int(*)(void*);Fn next=(Fn)dlsym((void*)-1L,"_ZN4OHOS10AppExecFwk11EventRunner3RunEv");int rc=next?next(self):-1;
    printf("EVENT_RUN_EXIT runner=%p rc=%d\n",self,rc);fflush(nullptr);return rc;
}

// Observe main-thread waits without changing request, result or errno.
extern "C" int *__errno_location();
struct TraceDlInfo {const char *file;void *base;const char *symbol;void *address;};
extern "C" int dladdr(const void*,TraceDlInfo*);
static void wait_log(const char *name,const void *caller,unsigned long begin,long arg,int result,bool done) {
    int saved=*__errno_location();TraceDlInfo info{};dladdr(caller,&info);
    printf("INIT_WAIT_%s name=%s tid=%ld now=%lu elapsed_ns=%lu arg=%ld rc=%d caller=%s+%lx symbol=%s\n",done?"END":"BEGIN",name,syscall(178),now_ns(),done?now_ns()-begin:0,arg,result,info.file?info.file:"?",(unsigned long)caller-(unsigned long)info.base,info.symbol?info.symbol:"?");
    fflush(nullptr);*__errno_location()=saved;
}
extern "C" int usleep(unsigned us) {
    using Fn=int(*)(unsigned);Fn next=(Fn)dlsym((void*)-1L,"usleep");
    bool log=getpid()==syscall(178)&&us>=50000;unsigned long start=now_ns();const void *caller=__builtin_return_address(0);
    if(log)wait_log("usleep",caller,start,us,0,false);int rc=next?next(us):-1;if(log)wait_log("usleep",caller,start,us,rc,true);return rc;
}
extern "C" unsigned sleep(unsigned seconds) {
    using Fn=unsigned(*)(unsigned);Fn next=(Fn)dlsym((void*)-1L,"sleep");bool log=getpid()==syscall(178);unsigned long start=now_ns();const void *caller=__builtin_return_address(0);
    if(log)wait_log("sleep",caller,start,seconds,0,false);unsigned rc=next?next(seconds):seconds;if(log)wait_log("sleep",caller,start,seconds,rc,true);return rc;
}
struct TraceTime {long sec,nsec;};
extern "C" int nanosleep(const TraceTime *request,TraceTime *remain) {
    using Fn=int(*)(const TraceTime*,TraceTime*);Fn next=(Fn)dlsym((void*)-1L,"nanosleep");
    long ns=request?request->sec*1000000000L+request->nsec:0;bool log=getpid()==syscall(178)&&ns>=1000000;unsigned long start=now_ns();const void *caller=__builtin_return_address(0);
    if(log)wait_log("nanosleep",caller,start,ns,0,false);int rc=next?next(request,remain):-1;if(log)wait_log("nanosleep",caller,start,ns,rc,true);return rc;
}
extern "C" int pthread_cond_timedwait(void *cond,void *mutex,const TraceTime *limit) {
    using Fn=int(*)(void*,void*,const TraceTime*);Fn next=(Fn)dlsym((void*)-1L,"pthread_cond_timedwait");
    bool log=getpid()==syscall(178);unsigned long start=now_ns();const void *caller=__builtin_return_address(0);
    if(log)wait_log("cond_timedwait",caller,start,limit?limit->sec:0,0,false);int rc=next?next(cond,mutex,limit):-1;if(log)wait_log("cond_timedwait",caller,start,0,rc,true);return rc;
}
extern "C" int poll(void *fds,unsigned long count,int timeout) {
    using Fn=int(*)(void*,unsigned long,int);Fn next=(Fn)dlsym((void*)-1L,"poll");bool log=getpid()==syscall(178);unsigned long start=now_ns();const void *caller=__builtin_return_address(0);
    if(log)wait_log("poll",caller,start,timeout,0,false);int rc=next?next(fds,count,timeout):-1;if(log)wait_log("poll",caller,start,timeout,rc,true);return rc;
}

// OHOS sptr return uses the verified AArch64 indirect-result x8 ABI.
// NRVO forwards the donor result into its caller-owned slot; this diagnostic
// neither creates nor destroys a RefBase strong reference.
struct SAResult {void *pointer;~SAResult(){}};
extern "C" SAResult sa_wait(void*,int,const void*) asm("_ZN4OHOS25SystemAbilityManagerProxy23GetSystemAbilityWrapperEiRKNSt3__h12basic_stringIcNS1_11char_traitsIcEENS1_9allocatorIcEEEE");
extern "C" SAResult sa_wait(void *self,int id,const void *device) {
    using Fn=SAResult(*)(void*,int,const void*);
    Fn next=(Fn)dlsym((void*)-1L,"_ZN4OHOS25SystemAbilityManagerProxy23GetSystemAbilityWrapperEiRKNSt3__h12basic_stringIcNS1_11char_traitsIcEENS1_9allocatorIcEEEE");
    char label[128];name_of(device,label);unsigned long start=now_ns();
    printf("SA_WAIT_BEGIN pid=%d tid=%ld id=%d device=%s now=%lu\n",getpid(),syscall(178),id,label,start);fflush(nullptr);
    unsigned long *frame=(unsigned long*)__builtin_frame_address(0);
    for(unsigned i=0;i<4&&frame;i++) {
        TraceDlInfo info{};dladdr((void*)frame[1],&info);
        printf("SA_WAIT_CALLER id=%d depth=%u pc=%s+%lx\n",id,i,info.file?info.file:"?",frame[1]-(unsigned long)info.base);
        unsigned long *parent=(unsigned long*)frame[0];if(parent<=frame||(unsigned long)parent-(unsigned long)frame>1048576)break;frame=parent;
    }
    SAResult result=next?next(self,id,device):SAResult{};
    printf("SA_WAIT_END pid=%d tid=%ld id=%d result=%p elapsed_ns=%lu now=%lu\n",getpid(),syscall(178),id,result.pointer,now_ns()-start,now_ns());fflush(nullptr);return result;
}
