
extern "C" int fork();
extern "C" int execv(const char*,char *const*);
extern "C" int waitpid(int,int*,int);
extern "C" long ptrace(int,int,void*,void*);
extern "C" int printf(const char*,...);
extern "C" int fflush(void*);
extern "C" long syscall(long,...);
extern "C" int *__errno_location();
extern "C" int __libc_start_main(int(*)(int,char**),int,char**,void*,void*,void*);
struct IoVec{void *base;unsigned long len;};
struct Regs{unsigned long x[31],sp,pc,pstate;};
static bool peek(int tid,unsigned long address,unsigned long *value){*__errno_location()=0;long r=ptrace(2,tid,(void*)address,nullptr);if(*__errno_location())return false;*value=r;return true;}
static void dump(int tid,int sig){
 Regs regs{};IoVec io{&regs,sizeof(regs)};long rc=ptrace(0x4204,tid,(void*)1,&io);
 printf("FAULT pid=%d signal=%d reg_rc=%ld pc=%lx sp=%lx fp=%lx lr=%lx pstate=%lx\n",tid,sig,rc,regs.pc,regs.sp,regs.x[29],regs.x[30],regs.pstate);
 printf("FAULT_CALLER pc=%lx\n",regs.pc);
 for(unsigned i=0;i<31;i++)printf("FAULT_REG x%u=%lx\n",i,regs.x[i]);
 unsigned long fp=regs.x[29];
 for(unsigned i=0;i<18&&fp;i++){unsigned long parent,lr;if(!peek(tid,fp,&parent)||!peek(tid,fp+8,&lr))break;printf("FAULT_FRAME depth=%u lr=%lx\n",i,lr);if(parent<=fp||parent-fp>1048576)break;fp=parent;}
 char path[64];const char prefix[]="/proc/";unsigned n=0;for(char c:prefix){if(c)path[n++]=c;}char digits[20];unsigned count=0;int value=tid;do{digits[count++]=(char)('0'+value%10);value/=10;}while(value);while(count)path[n++]=digits[--count];const char suffix[]="/maps";for(char c:suffix)path[n++]=c;
 long fd=syscall(56,-100,path,0,0);if(fd>=0){char bytes[4096];long size;fflush(nullptr);while((size=syscall(63,fd,bytes,sizeof(bytes)))>0)syscall(64,1,bytes,size);syscall(57,fd);}fflush(nullptr);
}
static int run(int argc,char **argv){
 if(argc<2)return 2;int child=fork();if(child<0)return 3;
 if(child==0){if(ptrace(0,0,nullptr,nullptr))syscall(94,4);execv(argv[1],argv+1);syscall(94,5);__builtin_trap();}
 int status=0;if(waitpid(child,&status,0)!=child)return 6;
 printf("FAULT_RUNNER_CHILD pid=%d target=%s\n",child,argv[1]);fflush(nullptr);
 if((status&255)!=127)return 7;
 long options=0x00000008UL|0x00000010UL|0x00100000UL; // TRACECLONE | EXITKILL; never syscall tracing.
 if(ptrace(0x4200,child,nullptr,(void*)options))return 8;
 ptrace(7,child,nullptr,nullptr);unsigned fault_count=0;
 while(true){int tid=waitpid(-1,&status,0x40000000);if(tid<0){if(*__errno_location()==4)continue;return 9;}
  if((status&127)==0){if(tid==child){printf("FAULT_RUNNER_EXIT code=%d\n",(status>>8)&255);fflush(nullptr);return (status>>8)&255;}continue;}
  if((status&255)!=127){if(tid==child){printf("FAULT_RUNNER_SIGNAL signal=%d\n",status&127);fflush(nullptr);return 128+(status&127);}continue;}
  int sig=(status>>8)&255;unsigned event=(unsigned)status>>16;
  if(sig==5&&event){ptrace(7,tid,nullptr,nullptr);continue;}
  if((sig==11||sig==6||sig==4||sig==7)&&fault_count<10){dump(tid,sig);++fault_count;}
  ptrace(7,tid,nullptr,(void*)(long)(sig==19?0:sig));
 }
}
extern "C" void runtime_start(unsigned long *stack){__libc_start_main(run,stack[0],(char**)(stack+1),nullptr,nullptr,nullptr);__builtin_trap();}
