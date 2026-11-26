/* Record public watchdog registration parameters; forward unchanged. */
extern "C" void *dlsym(void*,const char*);
extern "C" int printf(const char*,...);
extern "C" int fflush(void*);
extern "C" int getpid();
static void name_of(const void *source,char *out)
{
    const unsigned char *s=(const unsigned char*)source;unsigned long n=0;const char *text=nullptr;
    if(s){if(s[0]&1){n=*(const unsigned long*)(s+8);text=*(const char*const*)(s+16);}else{n=s[0]>>1;text=(const char*)s+1;}}
    if(n>127)n=127;for(unsigned long i=0;i<n;i++)out[i]=text[i];out[n]=0;
}
extern "C" int add_thread(void*,const void*,void*,unsigned long) asm("_ZN4OHOS9HiviewDFX8Watchdog9AddThreadERKNSt3__h12basic_stringIcNS2_11char_traitsIcEENS2_9allocatorIcEEEENS2_10shared_ptrINS_10AppExecFwk12EventHandlerEEEm");
extern "C" int add_thread(void *self,const void *name,void *handler,unsigned long interval)
{
    char label[128];name_of(name,label);printf("WATCHDOG_ADD pid=%d name=%s interval=%lu handler_arg=%p handler=%p\n",getpid(),label,interval,handler,handler?*(void**)handler:nullptr);fflush(nullptr);
    using Fn=int(*)(void*,const void*,void*,unsigned long);Fn next=(Fn)dlsym((void*)-1L,"_ZN4OHOS9HiviewDFX8Watchdog9AddThreadERKNSt3__h12basic_stringIcNS2_11char_traitsIcEENS2_9allocatorIcEEEENS2_10shared_ptrINS_10AppExecFwk12EventHandlerEEEm");
    int rc=next?next(self,name,handler,interval):-1;printf("WATCHDOG_ADD_RESULT name=%s rc=%d\n",label,rc);fflush(nullptr);return rc;
}
extern "C" int add_callback(void*,const void*,void*,void*,unsigned long) asm("_ZN4OHOS9HiviewDFX8Watchdog9AddThreadERKNSt3__h12basic_stringIcNS2_11char_traitsIcEENS2_9allocatorIcEEEENS2_10shared_ptrINS_10AppExecFwk12EventHandlerEEENS2_8functionIFvSA_iEEEm");
extern "C" int add_callback(void *self,const void *name,void *handler,void *callback,unsigned long interval)
{
    char label[128];name_of(name,label);printf("WATCHDOG_ADD_CALLBACK pid=%d name=%s interval=%lu handler=%p\n",getpid(),label,interval,handler?*(void**)handler:nullptr);fflush(nullptr);
    using Fn=int(*)(void*,const void*,void*,void*,unsigned long);Fn next=(Fn)dlsym((void*)-1L,"_ZN4OHOS9HiviewDFX8Watchdog9AddThreadERKNSt3__h12basic_stringIcNS2_11char_traitsIcEENS2_9allocatorIcEEEENS2_10shared_ptrINS_10AppExecFwk12EventHandlerEEENS2_8functionIFvSA_iEEEm");
    return next?next(self,name,handler,callback,interval):-1;
}
