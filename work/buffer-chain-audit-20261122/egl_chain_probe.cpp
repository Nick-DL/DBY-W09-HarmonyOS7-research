extern "C" int printf(const char *, ...);
extern "C" int fflush(void *);
extern "C" void *dlopen(const char *,int);
extern "C" void *dlsym(void *,const char *);
extern "C" char *dlerror();
extern "C" int __libc_start_main(int (*)(int,char**),int,char**,void*,void*,void*);
static int test(const char *name)
{
    void *lib=dlopen(name,2|256);
    printf("EGL_CHAIN library=%s handle=%p error=%s\n",name,lib,lib?"none":dlerror());
    if(!lib) return 1;
    auto get=(void*(*)(void*))dlsym(lib,"eglGetDisplay");
    auto init=(unsigned(*)(void*,int*,int*))dlsym(lib,"eglInitialize");
    auto error=(int(*)())dlsym(lib,"eglGetError");
    auto terminate=(unsigned(*)(void*))dlsym(lib,"eglTerminate");
    if(!get||!init||!error||!terminate)return 2;
    void *d=get(nullptr);int err=error();
    printf("EGL_CHAIN display=%p error=%x\n",d,err);
    fflush(nullptr);
    if(!d)return 3;
    int major=0,minor=0;unsigned ok=init(d,&major,&minor);err=error();
    printf("EGL_CHAIN initialized=%u version=%d.%d error=%x\n",ok,major,minor,err);
    if(ok)terminate(d);
    fflush(nullptr);
    return ok?0:4;
}
static int run(int,char**){int wrapped=test("/lib64/libEGL.so");int direct=test("/vendor/lib64/chipsetsdk/libEGL_impl.so");printf("EGL_CHAIN_RESULT wrapper=%d direct=%d\n",wrapped,direct);return direct;}
extern "C" void runtime_start(unsigned long *s){__libc_start_main(run,s[0],(char**)(s+1),nullptr,nullptr,nullptr);__builtin_trap();}
