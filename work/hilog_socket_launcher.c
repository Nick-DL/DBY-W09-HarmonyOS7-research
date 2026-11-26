/* Minimal init-style socket inheritance, confined to the experimental chroot. */
extern int socket(int,int,int),bind(int,const void *,unsigned),setsockopt(int,int,int,const void*,unsigned);
extern int setenv(const char*,const char*,int),snprintf(char*,unsigned long,const char*,...);
extern int execv(const char*,char *const *),unlink(const char*),chmod(const char*,unsigned);
extern long write(int,const void*,unsigned long);
extern int __libc_start_main(int (*)(int,char**,char**),int,char**,void*,void*,void*);
struct address {unsigned short family;char path[108];};
static int run(int argc,char **argv,char **envp) {
 (void)argc;(void)argv;(void)envp;
 const char *names[]={"hilogInput","hilogOutput","hilogControl","hilogControlPub"};
 for(int i=0;i<4;i++) {
  int fd=socket(1,i?5:2,0);if(fd<0)return 20+i;
  struct address a={.family=1};int n=snprintf(a.path,sizeof(a.path),"/dev/unix/socket/%s",names[i]);
  unlink(a.path);int on=1;
  if(setsockopt(fd,1,16,&on,sizeof(on)))return 30+i;
  if(bind(fd,&a,2+n+1))return 40+i;
  chmod(a.path,0666);
  char key[64],value[24];snprintf(key,sizeof(key),"OHOS_SOCKET_%s",names[i]);snprintf(value,sizeof(value),"%d",fd);
  if(setenv(key,value,1))return 50+i;
 }
 static const char ready[]="HILOG_SOCKETS_READY\n";
 write(1,ready,sizeof(ready)-1);
 char *args[]={"/system/bin/hilogd",0};execv(args[0],args);return 60;
}
void runtime_start(unsigned long *sp) {__libc_start_main(run,sp[0],(char**)(sp+1),0,0,0);__builtin_trap();}
