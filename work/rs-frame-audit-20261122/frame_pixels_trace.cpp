
extern "C" void *dlsym(void*,const char*);
extern "C" int printf(const char*,...);
extern "C" int fflush(void*);
extern "C" int getpid();
extern "C" int *__errno_location();
extern "C" int clock_gettime(int,void*);
static unsigned long now_ns(){struct{long s,n;}t{};clock_gettime(1,&t);return t.s*1000000000UL+t.n;}
static bool contains(const char *s,const char *part){if(!s)return false;for(;*s;++s){unsigned n=0;while(part[n]&&s[n]==part[n])++n;if(!part[n])return true;}return false;}
extern "C" void *fopen(const char *path,const char *mode){
 using Fn=void*(*)(const char*,const char*);Fn next=(Fn)dlsym((void*)-1L,"fopen");void *result=next?next(path,mode):nullptr;int saved=*__errno_location();
 if(contains(path,"bootpic")||contains(path,"bootanimation")){printf("FRAME_FILE pid=%d path=%s mode=%s result=%p errno=%d now=%lu\n",getpid(),path,mode,result,saved,now_ns());fflush(nullptr);}*__errno_location()=saved;return result;
}
extern "C" void *fopen64(const char *path,const char *mode){
 using Fn=void*(*)(const char*,const char*);Fn next=(Fn)dlsym((void*)-1L,"fopen64");void *result=next?next(path,mode):nullptr;int saved=*__errno_location();
 if(contains(path,"bootpic")||contains(path,"bootanimation")){printf("FRAME_FILE64 pid=%d path=%s mode=%s result=%p errno=%d now=%lu\n",getpid(),path,mode,result,saved,now_ns());fflush(nullptr);}*__errno_location()=saved;return result;
}
extern "C" bool image_decode(void*,const void*) asm("_ZN4OHOS5Rosen7Drawing5Image15MakeFromEncodedERKNSt3__h10shared_ptrINS1_4DataEEE");
extern "C" bool image_decode(void *self,const void *data_ref){
 using Fn=bool(*)(void*,const void*);Fn next=(Fn)dlsym((void*)-1L,"_ZN4OHOS5Rosen7Drawing5Image15MakeFromEncodedERKNSt3__h10shared_ptrINS1_4DataEEE");
 using Size=unsigned long(*)(const void*);Size size=(Size)dlsym((void*)-1L,"_ZNK4OHOS5Rosen7Drawing4Data7GetSizeEv");void *data=data_ref?*(void*const*)data_ref:nullptr;
 printf("FRAME_DECODE_BEGIN pid=%d image=%p data=%p bytes=%lu now=%lu\n",getpid(),self,data,data&&size?size(data):0,now_ns());fflush(nullptr);
 bool rc=next?next(self,data_ref):false;printf("FRAME_DECODE_END pid=%d result=%d now=%lu\n",getpid(),rc,now_ns());fflush(nullptr);return rc;
}
struct FrameResult{void *pointer;~FrameResult(){}};
extern "C" FrameResult request_frame(void*,int,int,unsigned long,bool,bool) asm("_ZN4OHOS5Rosen15RSSurfaceOhosGl12RequestFrameEiimbb");
extern "C" FrameResult request_frame(void *self,int w,int h,unsigned long stamp,bool afbc,bool protected_buffer){
 using Fn=FrameResult(*)(void*,int,int,unsigned long,bool,bool);Fn next=(Fn)dlsym((void*)-1L,"_ZN4OHOS5Rosen15RSSurfaceOhosGl12RequestFrameEiimbb");
 printf("FRAME_REQUEST_BEGIN pid=%d self=%p size=%dx%d stamp=%lu flags=%d/%d now=%lu\n",getpid(),self,w,h,stamp,afbc,protected_buffer,now_ns());fflush(nullptr);
 FrameResult result=next?next(self,w,h,stamp,afbc,protected_buffer):FrameResult{};
 printf("FRAME_REQUEST_END pid=%d frame=%p now=%lu\n",getpid(),result.pointer,now_ns());fflush(nullptr);return result;
}
extern "C" bool flush_frame(void*,void*,unsigned long) asm("_ZN4OHOS5Rosen15RSSurfaceOhosGl10FlushFrameERNSt3__h10unique_ptrINS0_14RSSurfaceFrameENS2_14default_deleteIS4_EEEEm");
extern "C" bool flush_frame(void *self,void *frame,unsigned long stamp){
 using Fn=bool(*)(void*,void*,unsigned long);Fn next=(Fn)dlsym((void*)-1L,"_ZN4OHOS5Rosen15RSSurfaceOhosGl10FlushFrameERNSt3__h10unique_ptrINS0_14RSSurfaceFrameENS2_14default_deleteIS4_EEEEm");
 bool rc=next?next(self,frame,stamp):false;printf("FRAME_FLUSH pid=%d self=%p frame=%p stamp=%lu rc=%d now=%lu\n",getpid(),self,frame?*(void**)frame:nullptr,stamp,rc,now_ns());fflush(nullptr);return rc;
}

// Client-only logging diagnostic: resolve the actual dictionary log format
// supplied in x6. Graphics/service calls remain forwarded; this log entry is
// captured on stdout instead of sent as an unresolved dictionary datagram.
extern "C" int vprintf(const char*,__builtin_va_list);
extern "C" int HiLogPrintDictNew(int type,int level,unsigned line,const char *file,const void *unused,long offset,const char *format,...){
 (void)type;(void)level;(void)line;(void)unused;(void)offset;
 if(!file||!format||(!contains(file,"BootAnimation")&&!contains(file,"boot_animation")&&!contains(file,"boot_picture")))return 0;
 char normalized[1024];unsigned j=0;
 for(unsigned i=0;format[i]&&j<sizeof(normalized)-1;i++){
  normalized[j++]=format[i];
  if(format[i]=='%'&&format[i+1]=='{') {unsigned k=i+2;while(format[k]&&format[k]!='}'&&k-i<32)++k;if(format[k]=='}')i=k;}
 }
 normalized[j]=0;printf("BOOT_DICT pid=%d now=%lu ",getpid(),now_ns());
 __builtin_va_list args;__builtin_va_start(args,format);int rc=vprintf(normalized,args);__builtin_va_end(args);printf("\n");fflush(nullptr);return rc;
}

struct CopyDlInfo{const char *file;void *base;const char *symbol;void *address;};
extern "C" int dladdr(const void*,CopyDlInfo*);
extern "C" int memcpy_s(void *dest,unsigned long maximum,const void *source,unsigned long count){
 using Fn=int(*)(void*,unsigned long,const void*,unsigned long);Fn next=(Fn)dlsym((void*)-1L,"memcpy_s");
 CopyDlInfo from{},provider{};dladdr(__builtin_return_address(0),&from);dladdr((void*)next,&provider);
 // Verified donor ReadImageFile loop copies once before checking EOF.
 // At exactly this call site, EOF has no bytes to copy; skip that operation.
 // No nonzero-byte copy, invalid pointer, or other call site is altered.
 if(maximum==0&&count==0&&dest&&source&&contains(from.file,"bootanimation")&&(unsigned long)__builtin_return_address(0)-(unsigned long)from.base==0x275f4){
  printf("FRAME_COPY_EOF_SKIPPED pid=%d caller=%s+275f4\n",getpid(),from.file);fflush(nullptr);return 0;
 }
 int rc=next?next(dest,maximum,source,count):-999;int saved=*__errno_location();
 if(rc||contains(from.file,"bootanimation")){printf("FRAME_COPY pid=%d dest=%p max=%lu source=%p count=%lu signed_count=%ld rc=%d caller=%s+%lx provider=%s now=%lu\n",getpid(),dest,maximum,source,count,(long)count,rc,from.file?from.file:"?",(unsigned long)__builtin_return_address(0)-(unsigned long)from.base,provider.file?provider.file:"?",now_ns());fflush(nullptr);}*__errno_location()=saved;return rc;
}
struct InflatePrefix{void *next_in;unsigned avail_in;unsigned long total_in;void *next_out;unsigned avail_out;unsigned long total_out;};
extern "C" int inflate(void *stream,int flush){
 using Fn=int(*)(void*,int);Fn next=(Fn)dlsym((void*)-1L,"inflate");InflatePrefix *s=(InflatePrefix*)stream;unsigned before_in=s?s->avail_in:0,before_out=s?s->avail_out:0;
 int rc=next?next(stream,flush):-999;CopyDlInfo provider{};dladdr((void*)next,&provider);
 printf("FRAME_INFLATE pid=%d flush=%d in=%u/%u out=%u/%u rc=%d provider=%s\n",getpid(),flush,before_in,s?s->avail_in:0,before_out,s?s->avail_out:0,rc,provider.file?provider.file:"?");fflush(nullptr);return rc;
}

static void h7_text(const void *p,char *out){const unsigned char *s=(const unsigned char*)p;unsigned long n=0;const char *text=nullptr;if(s){if(s[0]&1){n=*(const unsigned long*)(s+8);text=*(const char*const*)(s+16);}else{n=s[0]>>1;text=(const char*)s+1;}}if(n>127)n=127;for(unsigned long i=0;i<n;i++)out[i]=text[i];out[n]=0;}

static void object_type(const char *label,void *object){
 CopyDlInfo info{};void *vtable=object?*(void**)object:nullptr;if(vtable)dladdr(vtable,&info);
 printf("FRAME_OBJECT pid=%d role=%s object=%p vtable=%s+%lx symbol=%s\n",getpid(),label,object,info.file?info.file:"?",(unsigned long)vtable-(unsigned long)info.base,info.symbol?info.symbol:"?");
}
static void capture_canvas(void*,int,int,int);
extern "C" void *trace_start_observer(unsigned long tag,const void *name,void *caller,void *original_x19,void *original_fp){
 char text[128];h7_text(name,text);CopyDlInfo site{};dladdr(caller,&site);
 unsigned long offset=(unsigned long)caller-(unsigned long)site.base;
 if(contains(text,"BootAnimation")){printf("FRAME_DRAW_TRACE pid=%d tag=%lx name=%s caller=%s+%lx x19=%p fp=%p now=%lu\n",getpid(),tag,text,site.file?site.file:"?",offset,original_x19,original_fp,now_ns());
  if(contains(site.file,"bootanimation")&&offset==0x20da4&&original_x19){
   printf("FRAME_DRAW_STATE index=%d count=%d size=%dx%d\n",*(int*)((char*)original_x19+0x4c),*(int*)((char*)original_x19+0x60),*(int*)((char*)original_x19+0x44),*(int*)((char*)original_x19+0x48));
   object_type("surface",*(void**)((char*)original_x19+0x80));
  }
  if(contains(site.file,"bootanimation")&&offset==0x20e78&&original_x19){
   capture_canvas(*(void**)((char*)original_x19+0x90),*(int*)((char*)original_x19+0x44),*(int*)((char*)original_x19+0x48),*(int*)((char*)original_x19+0x4c));
  }fflush(nullptr);
 }
 return dlsym((void*)-1L,"StartTrace");
}
extern "C" void *trace_finish_observer(unsigned long tag,void *caller,void *original_x19,void *original_fp){
 (void)tag;CopyDlInfo site{};dladdr(caller,&site);unsigned long offset=(unsigned long)caller-(unsigned long)site.base;
 if(contains(site.file,"bootanimation")&&offset==0x20e00&&original_fp){
  // Verified native Draw stores RequestFrame's unique_ptr at sp=x29-0x20.
  void *frame=*(void**)((char*)original_fp-0x20);object_type("requested_frame",frame);fflush(nullptr);
 }
 if(contains(site.file,"bootanimation")&&offset==0x20ebc&&original_x19){
  object_type("flush_surface",original_x19);fflush(nullptr);
 }
 return dlsym((void*)-1L,"FinishTrace");
}
extern "C" void set_render_context(void*,void*) asm("_ZN4OHOS5Rosen13RSSurfaceOhos16SetRenderContextENSt3__h10shared_ptrINS0_13RenderContextEEE");
extern "C" void set_render_context(void *self,void *context){
 if(self){void **vtable=*(void***)self;for(unsigned index=0;index<6;index++){CopyDlInfo info{};dladdr(vtable[index],&info);printf("FRAME_SURFACE_VTABLE pid=%d self=%p slot=%u fn=%s+%lx symbol=%s\n",getpid(),self,index,info.file?info.file:"?",(unsigned long)vtable[index]-(unsigned long)info.base,info.symbol?info.symbol:"?");}fflush(nullptr);}
 using Fn=void(*)(void*,void*);Fn next=(Fn)dlsym((void*)-1L,"_ZN4OHOS5Rosen13RSSurfaceOhos16SetRenderContextENSt3__h10shared_ptrINS0_13RenderContextEEE");if(next)next(self,context);
}
extern "C" int OH_NativeWindow_NativeWindowRequestBuffer(void *window,void **buffer,int *fence){
 using Fn=int(*)(void*,void**,int*);Fn next=(Fn)dlsym((void*)-1L,"OH_NativeWindow_NativeWindowRequestBuffer");int rc=next?next(window,buffer,fence):-999;
 printf("FRAME_WINDOW_REQUEST pid=%d window=%p rc=%d buffer=%p fence=%d now=%lu\n",getpid(),window,rc,buffer?*buffer:nullptr,fence?*fence:-999,now_ns());fflush(nullptr);return rc;
}
extern "C" void *eglCreateWindowSurface(void *display,void *config,void *window,const int *attrs){
 using Fn=void*(*)(void*,void*,void*,const int*);Fn next=(Fn)dlsym((void*)-1L,"eglCreateWindowSurface");void *result=next?next(display,config,window,attrs):nullptr;
 printf("FRAME_EGL_WINDOW pid=%d window=%p surface=%p now=%lu\n",getpid(),window,result,now_ns());fflush(nullptr);return result;
}
extern "C" unsigned eglSwapBuffers(void *display,void *surface){
 using Fn=unsigned(*)(void*,void*);Fn next=(Fn)dlsym((void*)-1L,"eglSwapBuffers");unsigned rc=next?next(display,surface):0;
 printf("FRAME_EGL_SWAP pid=%d surface=%p rc=%u now=%lu\n",getpid(),surface,rc,now_ns());fflush(nullptr);return rc;
}

extern "C" void *calloc(unsigned long,unsigned long);
extern "C" void free(void*);
extern "C" int open(const char*,int,...);
extern "C" long write(int,const void*,unsigned long);
extern "C" int close(int);
extern "C" int snprintf(char*,unsigned long,const char*,...);
static void capture_canvas(void *frame,int width,int height,int index){
 if(!frame||width<=0||height<=0||width>4096||height>4096||index<1||index>3)return;
 // This GetCanvas slot is verified in native Draw at 0x20e3c/0x20e44.
 using Canvas=void*(*)(void*);void **vt=*(void***)frame;Canvas get=(Canvas)vt[6];void *canvas=get(frame);
 using Read=bool(*)(void*,const void*,void*,unsigned long,int,int);
 Read read=(Read)dlsym((void*)-1L,"_ZN4OHOS5Rosen7Drawing10CoreCanvas10ReadPixelsERKNS1_9ImageInfoEPvmii");
 struct ImageInfo {int width,height,color_type,alpha_type;void *space,*owner;};
 ImageInfo info{width,height,4,2,nullptr,nullptr}; // donor ImageInfo layout; RGBA8888/PREMUL.
 unsigned long bytes=(unsigned long)width*height*4;void *pixels=calloc(1,bytes);
 bool rc=canvas&&read&&pixels?read(canvas,&info,pixels,(unsigned long)width*4,0,0):false;
 long saved_bytes=0;unsigned long colored=0;char path[128]{};
 if(rc){
  const unsigned char *b=(const unsigned char*)pixels;for(unsigned long i=0;i<bytes;i+=4)if(b[i]||b[i+1]||b[i+2])++colored;
  snprintf(path,sizeof(path),"/frame-audit/native-frame-%d.rgba",index);int fd=open(path,577,0644);
  if(fd>=0){while((unsigned long)saved_bytes<bytes){long n=write(fd,(char*)pixels+saved_bytes,bytes-saved_bytes);if(n>0)saved_bytes+=n;else if(n<0&&*__errno_location()==4)continue;else break;}close(fd);}
 }
 printf("FRAME_PIXELS pid=%d index=%d frame=%p canvas=%p size=%dx%d rgba8888=1 read_rc=%d colored=%lu saved=%ld path=%s now=%lu\n",getpid(),index,frame,canvas,width,height,rc,colored,saved_bytes,path,now_ns());fflush(nullptr);free(pixels);
}
