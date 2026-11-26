/* Read-only policy queries; does not print key identifiers or add/remove keys. */
typedef unsigned long U;
static long sc(long nr,long a,long b,long c){register long x8 __asm__("x8")=nr;register long x0 __asm__("x0")=a;register long x1 __asm__("x1")=b;register long x2 __asm__("x2")=c;__asm__ volatile("svc 0":"+r"(x0):"r"(x8),"r"(x1),"r"(x2):"memory");return x0;}
static void out(const char*s){U n=0;while(s[n])n++;sc(64,1,(long)s,n);}
static void number(long v){char buf[32];int i=31;buf[i--]='\n';U n=v<0?-v:v;do{buf[i--]='0'+n%10;n/=10;}while(n);if(v<0)buf[i--]='-';sc(64,1,(long)(buf+i+1),31-i);}
void runtime_start(U *sp){(void)sp;
 const char *paths[]={"/data","/data/local/tmp","/data/h7-port-test-store","/data/h7-port-test-store/probe.txt"};
 for(int i=0;i<4;i++){
  out(paths[i]);out(" open=");long fd=sc(56,-100,(long)paths[i],0);number(fd);
  if(fd<0)continue;
  struct {U size;unsigned char policy[128];} arg;arg.size=128;
  long rc=sc(29,fd,0xc0096616,(long)&arg);out("FS_IOC_GET_ENCRYPTION_POLICY_EX=");number(rc);
  if(rc==0){out("policy_version=");number(arg.policy[0]);}
  sc(57,fd,0,0);
 }
 sc(93,0,0,0);
}
