
extern "C" void *dlopen(const char*,int);
extern "C" void *dlsym(void*,const char*);
extern "C" const char *dlerror();
extern "C" int dladdr(const void*,void*);
extern "C" int printf(const char*,...);
extern "C" int fflush(void*);
extern "C" int __libc_start_main(int(*)(int,char**),int,char**,void*,void*,void*);
struct DlInfo{const char *name;void *base;const char *symbol;void *address;};
static void *symbol(void *handle,const char *name){void *p=dlsym(handle,name);if(!p){printf("WINDOW_MISSING symbol=%s error=%s\n",name,dlerror());fflush(nullptr);}return p;}
static int run(int,char**){
 void *fwk=dlopen("/lib64/libsystem_ability_fwk.z.so",258);if(!fwk){printf("WINDOW_LOAD_FWK_FAILED %s\n",dlerror());return 10;}
 using Instance=void*(*)();auto local=(Instance)symbol(fwk,"_ZN4OHOS19LocalAbilityManager11GetInstanceEv");
 using Init=bool(*)(void*,const void*,int);auto init=(Init)symbol(fwk,"_ZN4OHOS19LocalAbilityManager25InitSystemAbilityProfilesERKNSt3__h12basic_stringIcNS1_11char_traitsIcEENS1_9allocatorIcEEEEi");
 using Ready=bool(*)(void*);auto ready=(Ready)symbol(fwk,"_ZN4OHOS19LocalAbilityManager30CheckSystemAbilityManagerReadyEv");if(!local||!init||!ready)return 11;
 void *manager=local();alignas(8) unsigned char path[24]{};const char *profile="/system/profile/f.json";unsigned length=0;while(profile[length])++length;if(length>22)return 12;
 path[0]=length*2;for(unsigned i=0;i<=length;i++)path[i+1]=profile[i];
 printf("WINDOW_INIT_BEGIN manager=%p profile=%s\n",manager,profile);fflush(nullptr);
 bool initialized=init(manager,path,-1);printf("WINDOW_INIT_RESULT result=%d\n",initialized);fflush(nullptr);if(!initialized)return 13;
 void *sms=dlopen("/window-lab/lib64/libsms.z.so",258);if(!sms){printf("WINDOW_LOAD_SMS_FAILED %s\n",dlerror());fflush(nullptr);return 14;}
 auto instance=(Instance)symbol(sms,"_ZN4OHOS5Rosen25MockSessionManagerService11GetInstanceEv");if(!instance)return 15;DlInfo sms_info{};if(!dladdr((void*)instance,&sms_info))return 16;
 using Register=bool(*)(void*);Register register_sms=(Register)((char*)sms_info.base+0x59614);void *service=instance();
 printf("WINDOW_REGISTER_BEGIN object=%p library=%s base=%p\n",service,sms_info.name,sms_info.base);fflush(nullptr);
 bool registered=register_sms(service);printf("WINDOW_REGISTER_RESULT result=%d\n",registered);fflush(nullptr);if(!registered)return 17;
 bool samgr_ready=ready(manager);printf("WINDOW_SAMGR_READY result=%d\n",samgr_ready);fflush(nullptr);if(!samgr_ready)return 18;
 DlInfo fwk_info{};if(!dladdr((void*)local,&fwk_info))return 19;
 using Run=bool(*)(void*,int);auto start=(Run)((char*)fwk_info.base+0x17de0);
 printf("WINDOW_RUN_BEGIN\n");fflush(nullptr);bool started=start(manager,-1);printf("WINDOW_RUN_RESULT result=%d\n",started);fflush(nullptr);if(!started)return 20;
 using Timed=void(*)(void*);((Timed)((char*)fwk_info.base+0x18014))(manager);
 using Join=void(*)();Join join=(Join)symbol(fwk,"_ZN4OHOS11IPCSkeleton14JoinWorkThreadEv");if(!join)return 21;
 printf("WINDOW_JOIN_BEGIN\n");fflush(nullptr);join();printf("WINDOW_JOIN_RETURN\n");fflush(nullptr);return 22;
}
extern "C" void runtime_start(unsigned long *stack){__libc_start_main(run,stack[0],(char**)(stack+1),nullptr,nullptr,nullptr);__builtin_trap();}
