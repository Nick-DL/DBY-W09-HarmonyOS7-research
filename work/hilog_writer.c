extern int HiLogPrint(int,int,unsigned,const char*,const char*,...);
extern int HiLogIsLoggable(unsigned,const char*,int),HilogGetSocketFd(void);
extern int *__errno_location(void);
extern int __libc_start_main(int (*)(int,char**,char**),int,char**,void*,void*,void*);
extern int snprintf(char*,unsigned long,const char*,...);
extern long write(int,const void*,unsigned long);
static int run(int argc,char **argv,char **envp) {
 (void)argc;(void)argv;(void)envp;
 char msg[128];int allowed=HiLogIsLoggable(0x0d003f00,"DBY_H7_TEST",6);
 int fd=HilogGetSocketFd();int err=*__errno_location();
 int n=snprintf(msg,sizeof(msg),"HILOG_LOGGABLE=%d SOCKET_FD=%d ERRNO=%d\n",allowed,fd,err);write(1,msg,n);
 int rc=HiLogPrint(3,6,0x0d003f00,"DBY_H7_TEST","%{public}s","DBY_H7_LOG_ROUNDTRIP_20261107");
 n=snprintf(msg,sizeof(msg),"HILOG_WRITE_RETURN=%d\n",rc);write(1,msg,n);return rc<0;
}
void runtime_start(unsigned long *sp) {__libc_start_main(run,sp[0],(char**)(sp+1),0,0,0);__builtin_trap();}
