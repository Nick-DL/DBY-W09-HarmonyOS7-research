/* Read-only AArch64 kernel-interface probe. No libc or token mutations. */
typedef unsigned long U;
static long sc(long nr,long a,long b,long c){register long x8 __asm__("x8")=nr;register long x0 __asm__("x0")=a;register long x1 __asm__("x1")=b;register long x2 __asm__("x2")=c;__asm__ volatile("svc 0":"+r"(x0):"r"(x8),"r"(x1),"r"(x2):"memory");return x0;}
static void out(const char*s){U n=0;while(s[n])n++;sc(64,1,(long)s,n);}
static void hex(U v){char b[19]="0x0000000000000000\n";for(int i=17;i>=2;i--){b[i]="0123456789abcdef"[v&15];v>>=4;}sc(64,1,(long)b,19);}
static long op(const char*p){long fd=sc(56,-100,(long)p,0);out(p);out(" open=");hex(fd);return fd;}
static void query(long fd,U cmd,void *buf){out("ioctl ");hex(cmd);out("result ");hex(sc(29,fd,cmd,(long)buf));}
void _start(void){
 U a[8]={0};long fd=op("/dev/binder");
 if(fd>=0){query(fd,0xc008621e,a);out("feature_bits ");hex(a[0]);query(fd,0xc020621f,a);query(fd,0xc0286220,a);sc(57,fd,0,0);}
 fd=op("/dev/access_token_id");if(fd>=0){query(fd,0x80084101,a);query(fd,0x80084103,a);sc(57,fd,0,0);}
 const char *nodes[]={"/dev/dri/card0","/dev/dri/renderD128"};
 for(int i=0;i<2;i++){fd=op(nodes[i]);if(fd>=0){U v[8]={0};query(fd,0xc0406400,v);out("drm_version_packed ");hex(v[0]);sc(57,fd,0,0);}}
 sc(93,0,0,0);for(;;){}
}
