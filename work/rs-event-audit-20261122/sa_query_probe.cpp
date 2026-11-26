
extern "C" int printf(const char*,...);
extern "C" int fflush(void*);
extern "C" int __libc_start_main(int(*)(int,char**),int,char**,void*,void*,void*);
struct SARef {void *pointer;~SARef(){}};
extern "C" void *client_instance() asm("_ZN4OHOS26SystemAbilityManagerClient11GetInstanceEv");
extern "C" SARef client_manager(void*) asm("_ZN4OHOS26SystemAbilityManagerClient23GetSystemAbilityManagerEv");
// Donor ISystemAbilityManager interface sits at +112 within its proxy.
// Its exported adjustor thunk accepts the interface pointer unchanged.
extern "C" SARef check_ability(void*,int) asm("_ZThn112_N4OHOS25SystemAbilityManagerProxy18CheckSystemAbilityEi");
static int run(int argc,char **argv) {
    if(argc!=2)return 2;int id=0;for(const char *s=argv[1];*s;s++){if(*s<'0'||*s>'9')return 3;id=id*10+*s-'0';}
    void *client=client_instance();SARef mgr=client_manager(client);
    if(!mgr.pointer){printf("SA_QUERY id=%d manager=null\n",id);fflush(nullptr);return 4;}
    SARef service=check_ability(mgr.pointer,id);
    printf("SA_QUERY id=%d manager=%p service=%p\n",id,mgr.pointer,service.pointer);fflush(nullptr);return service.pointer?0:1;
}
extern "C" void runtime_start(unsigned long *stack){__libc_start_main(run,stack[0],(char**)(stack+1),nullptr,nullptr,nullptr);__builtin_trap();}
