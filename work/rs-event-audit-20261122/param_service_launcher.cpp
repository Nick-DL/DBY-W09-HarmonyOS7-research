
extern "C" int *__errno_location();
extern "C" int printf(const char*,...);
extern "C" int fflush(void*);
extern "C" int open(const char*,int,...);
extern "C" int close(int);
extern "C" int ioctl(int,unsigned long,...);
extern "C" int setenv(const char*,const char*,int);
extern "C" int execv(const char*,char *const*);
extern "C" int __libc_start_main(int(*)(int,char**),int,char**,void*,void*,void*);
static int run(int argc,char **argv) {
    if(argc<2)return 2;
    unsigned long token=671783669UL;int fd=open("/dev/access_token_id",2);if(fd<0)return 3;
    if(ioctl(fd,0x40084102UL,&token)){close(fd);return 4;}
    unsigned long readback=0;int rc=ioctl(fd,0x80084101UL,&readback);close(fd);
    printf("PARAM_IDENTITY_BEFORE_EXEC target=%s set_rc=%d token=%lu\n",argv[1],rc,readback);fflush(nullptr);
    if(rc||readback!=token)return 5;
    if(setenv("LD_PRELOAD","/lib64/libh7_param_identity_trace.so",1))return 6;
    execv(argv[1],argv+1);printf("PARAM_EXEC_FAILED errno=%d\n",*__errno_location());fflush(nullptr);return 7;
}
extern "C" void runtime_start(unsigned long *stack){__libc_start_main(run,stack[0],(char**)(stack+1),nullptr,nullptr,nullptr);__builtin_trap();}
