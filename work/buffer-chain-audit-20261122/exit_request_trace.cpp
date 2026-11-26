/* Observe termination requests without changing their requested outcome. */
extern "C" void *dlsym(void *,const char *);
extern "C" int printf(const char *,...);
extern "C" int fflush(void *);
extern "C" long syscall(long,...);
struct IoVec { void *base; unsigned long size; };
static void observe(const char *name,int status,void *caller,void *frame)
{
    long pid=syscall(172);
    printf("EXITREQ name=%s pid=%ld status=%d\n",name,pid,status);
    printf("EXITREQ_CALLER pc=%lx\n",(unsigned long)caller);
    unsigned long fp=(unsigned long)frame;
    for(unsigned i=0;i<12&&fp;i++){
        unsigned long words[2];IoVec local{words,sizeof(words)},remote{(void*)fp,sizeof(words)};
        if(syscall(270,pid,&local,1,&remote,1,0)!=sizeof(words))break;
        printf("EXITREQ_FRAME depth=%u lr=%lx\n",i,words[1]);
        if(words[0]<=fp||words[0]-fp>0x100000)break;
        fp=words[0];
    }
    long fd=syscall(56,-100,"/proc/self/maps",0,0);
    if(fd>=0){char bytes[4096];long n;fflush(nullptr);while((n=syscall(63,fd,bytes,sizeof(bytes)))>0)syscall(64,1,bytes,n);syscall(57,fd);}
    fflush(nullptr);
}
static __attribute__((noreturn)) void forward(const char *name,int status)
{
    using Fn=void(*)(int);Fn next=(Fn)dlsym((void*)-1L,name);
    if(next)next(status);
    syscall(94,status);__builtin_trap();
}
extern "C" __attribute__((noreturn)) void exit(int status){observe("exit",status,__builtin_return_address(0),__builtin_frame_address(0));forward("exit",status);}
extern "C" __attribute__((noreturn)) void _exit(int status){observe("_exit",status,__builtin_return_address(0),__builtin_frame_address(0));forward("_exit",status);}
extern "C" __attribute__((noreturn)) void _Exit(int status){observe("_Exit",status,__builtin_return_address(0),__builtin_frame_address(0));forward("_Exit",status);}
