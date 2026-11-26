/* Minimal workspace initialization inside the isolated donor root only. */
extern int InitParamWorkSpace(int,const void*);
extern int mkdir(const char*,unsigned),printf(const char*,...);
extern int __libc_start_main(int (*)(int,char**,char**),int,char**,void*,void*,void*);
struct workspace_ops {unsigned char updaterMode;void *logFunc,*setfilecon,*getServiceGroupIdByPid;};
static int run(int argc,char **argv,char **env){(void)argc;(void)argv;(void)env;
 mkdir("/dev/__parameters__",0700);
 struct workspace_ops ops={0};
 int rc=InitParamWorkSpace(0,&ops);
 printf("PARAM_WORKSPACE_INIT=%d\n",rc);
 return rc?1:0;
}
void runtime_start(unsigned long *sp){__libc_start_main(run,sp[0],(char**)(sp+1),0,0,0);__builtin_trap();}
