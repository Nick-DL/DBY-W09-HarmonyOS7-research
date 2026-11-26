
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
