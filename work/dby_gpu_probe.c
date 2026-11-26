/* Adapted from the local Samsung reference offscreen probe; AArch64 donor libc ABI. */
#define NULL ((void*)0)
#define RTLD_NOW 2
#define RTLD_GLOBAL 256
extern int printf(const char*,...),puts(const char*);
extern void *dlopen(const char*,int),*dlsym(void*,const char*);
extern char *dlerror(void);
extern int __libc_start_main(int (*)(int,char**,char**),int,char**,void*,void*,void*);

/* Off-screen only: no compositor, mode setting, native windows, or firmware writes. */
typedef void *Handle;
typedef unsigned int Bool;
#define LOAD(name, result, args) result (*name) args = dlsym(egl, #name); if (!name) { puts("Missing " #name); return 2; }
static int probe_main(void)
{
    void *egl = dlopen("/vendor/lib64/chipsetsdk/libEGL_impl.so", RTLD_NOW | RTLD_GLOBAL);
    if (!egl) { printf("dlopen: %s\n", dlerror()); return 1; }
    LOAD(eglGetDisplay, Handle, (void *));
    LOAD(eglInitialize, Bool, (Handle,int*,int*));
    LOAD(eglGetError, int, (void));
    LOAD(eglQueryString, const char*, (Handle,int));
    LOAD(eglChooseConfig, Bool, (Handle,const int*,Handle*,int,int*));
    LOAD(eglBindAPI, Bool, (unsigned));
    LOAD(eglCreateContext, Handle, (Handle,Handle,Handle,const int*));
    LOAD(eglCreatePbufferSurface, Handle, (Handle,Handle,const int*));
    LOAD(eglMakeCurrent, Bool, (Handle,Handle,Handle,Handle));
    LOAD(eglGetProcAddress, void*, (const char*));
    LOAD(eglDestroySurface, Bool, (Handle,Handle));
    LOAD(eglDestroyContext, Bool, (Handle,Handle));
    LOAD(eglTerminate, Bool, (Handle));
    Handle display = eglGetDisplay(NULL);
    int major=0, minor=0;
    if (!eglInitialize(display,&major,&minor)) { printf("eglInitialize failed: 0x%x\n",eglGetError()); return 3; }
    printf("EGL %d.%d vendor=%s version=%s\n",major,minor,eglQueryString(display,0x3053),eglQueryString(display,0x3054));
    int attrs[]={0x3033,1,0x3040,4,0x3024,8,0x3023,8,0x3022,8,0x3021,8,0x3038};
    Handle config=NULL;int count=0;
    if (!eglChooseConfig(display,attrs,&config,1,&count)||!count) { printf("No pbuffer config: 0x%x\n",eglGetError());return 4; }
    eglBindAPI(0x30a0);
    int context_attrs[]={0x3098,2,0x3038};
    Handle context=eglCreateContext(display,config,NULL,context_attrs);
    int surface_attrs[]={0x3057,16,0x3056,16,0x3038};
    Handle surface=eglCreatePbufferSurface(display,config,surface_attrs);
    if (!context||!surface||!eglMakeCurrent(display,surface,surface,context)) { printf("Context/surface failed: 0x%x\n",eglGetError());return 5; }
    const unsigned char *(*getString)(unsigned)=eglGetProcAddress("glGetString");
    void (*clearColor)(float,float,float,float)=eglGetProcAddress("glClearColor");
    void (*clear)(unsigned)=eglGetProcAddress("glClear");
    void (*readPixels)(int,int,int,int,unsigned,unsigned,void*)=eglGetProcAddress("glReadPixels");
    unsigned (*getError)(void)=eglGetProcAddress("glGetError");
    if (!getString||!clearColor||!clear||!readPixels||!getError)return 6;
    printf("GL renderer=%s version=%s\n",getString(0x1f01),getString(0x1f02));
    unsigned char pixel[4]={0};
    clearColor(1,0,0,1);clear(0x4000);
    readPixels(0,0,1,1,0x1908,0x1401,pixel);
    unsigned error=getError();
    printf("RGBA=%u,%u,%u,%u GLerror=0x%x\n",pixel[0],pixel[1],pixel[2],pixel[3],error);
    eglMakeCurrent(display,NULL,NULL,NULL);eglDestroySurface(display,surface);eglDestroyContext(display,context);eglTerminate(display);
    return error==0 && pixel[0]==255 && pixel[1]==0 && pixel[2]==0 && pixel[3]==255 ? 0:7;
}

static int run(int argc,char **argv,char **envp) {(void)argc;(void)argv;(void)envp;return probe_main();}
void runtime_start(unsigned long *sp) {__libc_start_main(run,sp[0],(char**)(sp+1),0,0,0);__builtin_trap();}
