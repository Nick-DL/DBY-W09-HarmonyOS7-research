/* Trace only standard EGL C entry points, forwarding every call unchanged. */
extern "C" void *dlsym(void *, const char *);
extern "C" int printf(const char *, ...);
extern "C" int fflush(void *);
extern "C" int getpid();
using P = void *;
#define NEXT(name, result, args) auto next = reinterpret_cast<result (*) args>(dlsym((void *)-1L, #name))
#define LOG(...) do { printf("EGL_TRACE pid=%d ",getpid()); printf(__VA_ARGS__); fflush(nullptr); } while(0)
extern "C" P eglGetDisplay(P native) { NEXT(eglGetDisplay,P,(P)); P r=next?next(native):nullptr; LOG("eglGetDisplay native=%p result=%p\n",native,r); return r; }
extern "C" unsigned eglInitialize(P d,int *major,int *minor) { NEXT(eglInitialize,unsigned,(P,int*,int*));unsigned r=next?next(d,major,minor):0;LOG("eglInitialize d=%p result=%u version=%d.%d\n",d,r,major?*major:-1,minor?*minor:-1);return r; }
extern "C" unsigned eglChooseConfig(P d,const int *a,P *c,int cap,int *n) { NEXT(eglChooseConfig,unsigned,(P,const int*,P*,int,int*));unsigned r=next?next(d,a,c,cap,n):0;LOG("eglChooseConfig result=%u count=%d cap=%d\n",r,n?*n:-1,cap);return r; }
extern "C" unsigned eglBindAPI(unsigned a) { NEXT(eglBindAPI,unsigned,(unsigned));unsigned r=next?next(a):0;LOG("eglBindAPI api=%x result=%u\n",a,r);return r; }
extern "C" P eglCreateContext(P d,P c,P share,const int *a) { NEXT(eglCreateContext,P,(P,P,P,const int*));P r=next?next(d,c,share,a):nullptr;LOG("eglCreateContext d=%p config=%p share=%p first_attr=%x first_value=%x result=%p\n",d,c,share,a?a[0]:0,a?a[1]:0,r);return r; }
extern "C" P eglCreatePbufferSurface(P d,P c,const int *a) { NEXT(eglCreatePbufferSurface,P,(P,P,const int*));P r=next?next(d,c,a):nullptr;LOG("eglCreatePbufferSurface result=%p\n",r);return r; }
extern "C" unsigned eglMakeCurrent(P d,P a,P b,P c) { NEXT(eglMakeCurrent,unsigned,(P,P,P,P));unsigned r=next?next(d,a,b,c):0;LOG("eglMakeCurrent d=%p context=%p result=%u\n",d,c,r);return r; }
extern "C" int eglGetError() { NEXT(eglGetError,int,());int r=next?next():-1;LOG("eglGetError result=%x\n",r);return r; }
extern "C" P eglGetProcAddress(const char *n) { NEXT(eglGetProcAddress,P,(const char*));P r=next?next(n):nullptr;if(n&&n[0]=='e'&&n[1]=='g'&&n[2]=='l')LOG("eglGetProcAddress name=%s result=%p\n",n,r);return r; }
