
extern "C" int printf(const char*,...);
extern "C" int fflush(void*);
extern "C" int open(const char*,int,...);
extern "C" int close(int);
extern "C" int ioctl(int,unsigned long,...);
extern "C" int getpid();
extern "C" unsigned getuid();
extern "C" void *dlsym(void*,const char*);
__attribute__((constructor)) static void identity() {
    unsigned long token=0;int fd=open("/dev/access_token_id",2);int rc=fd<0?-999:ioctl(fd,0x80084101UL,&token);if(fd>=0)close(fd);
    printf("PARAM_IDENTITY_AFTER_EXEC pid=%d uid=%u kernel_rc=%d token=%lu\n",getpid(),getuid(),rc,token);fflush(nullptr);
}
