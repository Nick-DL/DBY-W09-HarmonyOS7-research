extern "C" int printf(const char*,...);
extern "C" int fflush(void*);
extern "C" unsigned long strlen(const char*);
extern "C" void *dlopen(const char*,int);
extern "C" void *dlsym(void*,const char*);
extern "C" char *dlerror();
extern "C" int __libc_start_main(int(*)(int,char**),int,char**,void*,void*,void*);
struct String{alignas(8) unsigned char bytes[24]{};};
static int run(int,char**) {
 void *cpp=dlopen("libc++.so",0x102),*sdk=dlopen("libaccesstoken_sdk.z.so",0x102);
 if(!cpp||!sdk){printf("TOKEN_QUERY_DLOPEN_FAILED %s\n",dlerror());return 2;}
 auto init=(void(*)(void*,const char*,unsigned long))dlsym(cpp,"_ZNSt3__h12basic_stringIcNS_11char_traitsIcEENS_9allocatorIcEEE6__initEPKcm");
 auto destroy=(void(*)(void*))dlsym(cpp,"_ZNSt3__h12basic_stringIcNS_11char_traitsIcEENS_9allocatorIcEEED1Ev");
 auto native=(unsigned(*)(const void*))dlsym(sdk,"_ZN4OHOS8Security11AccessToken14AccessTokenKit16GetNativeTokenIdERKNSt3__h12basic_stringIcNS3_11char_traitsIcEENS3_9allocatorIcEEEE");
 auto verify=(int(*)(unsigned,const void*))dlsym(sdk,"_ZN4OHOS8Security11AccessToken14AccessTokenKit17VerifyAccessTokenEjRKNSt3__h12basic_stringIcNS3_11char_traitsIcEENS3_9allocatorIcEEEE");
 auto verifyIPC=(int(*)(unsigned,const void*,bool))dlsym(sdk,"_ZN4OHOS8Security11AccessToken14AccessTokenKit17VerifyAccessTokenEjRKNSt3__h12basic_stringIcNS3_11char_traitsIcEENS3_9allocatorIcEEEEb");
 auto type=(int(*)(unsigned))dlsym(sdk,"_ZN4OHOS8Security11AccessToken14AccessTokenKit16GetTokenTypeFlagEj");
 if(!init||!destroy||!native||!verify||!verifyIPC||!type){printf("TOKEN_QUERY_DLSYM_FAILED %s\n",dlerror());return 3;}
 struct Test{const char *role,*permission;bool expectGrant;};
 Test tests[]={{"accesstoken_service","ohos.permission.ACCESS_SERVICE_DM",true},{"foundation","ohos.permission.MANAGE_HAP_TOKENID",true},{"foundation","ohos.permission.MANAGE_SETTINGS",true},{"render_service","ohos.permission.REPORT_RESOURCE_SCHEDULE_EVENT",true},{"appspawn","ohos.permission.MANAGE_HAP_TOKENID",false}};
 unsigned errors=0;
 for(auto &t:tests){
  String role{},perm{};init(&role,t.role,strlen(t.role));init(&perm,t.permission,strlen(t.permission));
  unsigned id=native(&role);int kind=type(id);int defaultResult=verify(id,&perm);int rc=verifyIPC(id,&perm,true);
  bool pass=id&&((rc==0)==t.expectGrant);
  printf("TOKEN_QUERY role=%s token=%u type=%d permission=%s default_result=%d ipc_result=%d expect_granted=%d pass=%d\n",t.role,id,kind,t.permission,defaultResult,rc,t.expectGrant,pass);fflush(nullptr);
  if(!pass)++errors;destroy(&role);destroy(&perm);
 }
 String missing{};const char *invalid="h7.lab.no_such_process_20261122";init(&missing,invalid,strlen(invalid));unsigned id=native(&missing);destroy(&missing);
 printf("TOKEN_QUERY_NEGATIVE unknown_process_token=%u pass=%d\n",id,id==0);fflush(nullptr);if(id)++errors;
 return errors?4:0;
}
extern "C" void runtime_start(unsigned long *stack){__libc_start_main(run,stack[0],(char**)(stack+1),nullptr,nullptr,nullptr);__builtin_trap();}
