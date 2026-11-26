// Native token provisioning and exec using the donor's actual C API.
extern "C" int printf(const char*,...);
extern "C" int fflush(void*);
extern "C" int strcmp(const char*,const char*);
extern "C" int *__errno_location();
extern "C" void *dlopen(const char*,int);
extern "C" void *dlsym(void*,const char*);
extern "C" char *dlerror();
extern "C" int open(const char*,int,...);
extern "C" int close(int);
extern "C" int ioctl(int,unsigned long,...);
extern "C" int setenv(const char*,const char*,int);
extern "C" char *getenv(const char*);
extern "C" int execv(const char*,char *const*);
extern "C" unsigned getuid();
extern "C" int __libc_start_main(int(*)(int,char**),int,char**,void*,void*,void*);
struct NativeTokenInfoParams {
 int dcapsNum,permsNum,aclsNum;
 const char **dcaps,**perms,**acls;
 const char *processName,*aplStr;
 int uid;
};
static_assert(sizeof(NativeTokenInfoParams)==64);
static_assert(__builtin_offsetof(NativeTokenInfoParams,uid)==56);
#include "native_roles.inc"
static int run(int argc,char **argv) {
 if(argc<2)return 2;
 if(getuid()!=0){printf("NATIVE_WRONG_LAB_UID=%u\n",getuid());return 3;}
 void *lib=dlopen("libnativetoken_shared.z.so",0x102);
 if(!lib){printf("NATIVE_DLOPEN_FAILED=%s\n",dlerror());return 4;}
 auto get=(unsigned long long(*)(NativeTokenInfoParams*))dlsym(lib,"GetAccessTokenId");
 if(!get){printf("NATIVE_DLSYM_FAILED=%s\n",dlerror());return 5;}
 bool seed=strcmp(argv[1],"--seed-only")==0;unsigned long token=0;
 for(auto &r:roles){
  if(!seed&&strcmp(r.processName,argv[1]))continue;
  unsigned long long t=get(&r);
  printf("NATIVE_TOKEN role=%s uid=%d apl=%s permissions=%d acls=%d dcaps=%d token=%llu\n",r.processName,r.uid,r.aplStr,r.permsNum,r.aclsNum,r.dcapsNum,t);fflush(nullptr);
  if(!t)return 6;
  token=(unsigned long)t;
 }
 if(seed)return 0;
 if(!token||argc<3)return 7;
 int fd=open("/dev/access_token_id",2);if(fd<0)return 8;
 int setrc=ioctl(fd,0x40084102UL,&token);
 unsigned long actual=0;int getrc=ioctl(fd,0x80084101UL,&actual);close(fd);
 printf("NATIVE_IDENTITY_BEFORE_EXEC role=%s uid=%u set_rc=%d get_rc=%d token=%lu actual=%lu target=%s\n",argv[1],getuid(),setrc,getrc,token,actual,argv[2]);fflush(nullptr);
 if(setrc||getrc||actual!=token)return 9;
 if(const char *preload=getenv("H7_IDENTITY_PRELOAD")){if(setenv("LD_PRELOAD",preload,1))return 10;}
 execv(argv[2],argv+2);
 printf("NATIVE_EXEC_FAILED errno=%d\n",*__errno_location());fflush(nullptr);return 11;
}
extern "C" void runtime_start(unsigned long *stack){__libc_start_main(run,stack[0],(char**)(stack+1),nullptr,nullptr,nullptr);__builtin_trap();}
