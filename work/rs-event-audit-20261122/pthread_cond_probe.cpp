extern "C" int printf(const char*,...);
extern "C" int fflush(void*);
extern "C" int usleep(unsigned);
extern "C" int clock_gettime(int,void*);
extern "C" int pthread_create(unsigned long*,const void*,void*(*)(void*),void*);
extern "C" int pthread_join(unsigned long,void**);
extern "C" int pthread_mutex_init(void*,const void*);
extern "C" int pthread_mutex_lock(void*);
extern "C" int pthread_mutex_unlock(void*);
extern "C" int pthread_mutex_destroy(void*);
extern "C" int pthread_cond_init(void*,const void*);
extern "C" int pthread_cond_timedwait(void*,void*,const void*);
extern "C" int pthread_cond_signal(void*);
extern "C" int pthread_cond_destroy(void*);
extern "C" int __libc_start_main(int(*)(int,char**),int,char**,void*,void*,void*);
struct Time { long sec,nsec; };
alignas(16) static unsigned char mutex[128],condition[128];
static bool ready=false;static int waited=-1;static long elapsed=0;
static void *waiter(void*)
{
    pthread_mutex_lock(mutex);Time deadline{},start{},end{};clock_gettime(0,&deadline);deadline.sec+=3;clock_gettime(1,&start);
    while(!ready){waited=pthread_cond_timedwait(condition,mutex,&deadline);if(waited)break;}
    clock_gettime(1,&end);elapsed=(end.sec-start.sec)*1000000+(end.nsec-start.nsec)/1000;
    printf("COND_WAIT rc=%d ready=%d elapsed_us=%ld\n",waited,ready,elapsed);
    pthread_mutex_unlock(mutex);return nullptr;
}
static int run(int,char**)
{
    int mi=pthread_mutex_init(mutex,nullptr),ci=pthread_cond_init(condition,nullptr);unsigned long thread=0;
    int created=(mi||ci)?-1:pthread_create(&thread,nullptr,waiter,nullptr);
    printf("COND_SETUP mutex=%d cond=%d thread=%d\n",mi,ci,created);fflush(nullptr);if(created)return 2;
    usleep(100000);pthread_mutex_lock(mutex);ready=true;int signaled=pthread_cond_signal(condition);pthread_mutex_unlock(mutex);
    int joined=pthread_join(thread,nullptr);int cd=pthread_cond_destroy(condition),md=pthread_mutex_destroy(mutex);
    bool pass=waited==0&&ready&&elapsed<1000000&&signaled==0&&joined==0&&cd==0&&md==0;
    printf("COND_RESULT signal=%d join=%d destroy=%d/%d pass=%d\n",signaled,joined,cd,md,pass);return pass?0:3;
}
extern "C" void runtime_start(unsigned long*s){__libc_start_main(run,s[0],(char**)(s+1),nullptr,nullptr,nullptr);__builtin_trap();}
