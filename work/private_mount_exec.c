typedef unsigned long U;
static long call(long nr,long a,long b,long c,long d,long e) {
 register long x8 __asm__("x8")=nr;register long x0 __asm__("x0")=a;register long x1 __asm__("x1")=b;
 register long x2 __asm__("x2")=c;register long x3 __asm__("x3")=d;register long x4 __asm__("x4")=e;
 __asm__ volatile("svc 0":"+r"(x0):"r"(x8),"r"(x1),"r"(x2),"r"(x3),"r"(x4):"memory");return x0;
}
void runtime_start(U *sp) {
 U argc=*sp;char **argv=(char**)(sp+1);char **env=argv+argc+1;
 if(argc<2)call(93,2,0,0,0,0);
 if(argc==4 && argv[1][0]=='-' && argv[1][1]=='b' && argv[1][2]==0) {
  long result=call(40,(long)argv[2],(long)argv[3],0,4096,0);
  call(93,result<0?-result:0,0,0,0,0);
 }
 long rc=call(40,0,(long)"/",0,(1UL<<18)|(1UL<<14),0);
 if(rc<0){call(64,2,(long)"PRIVATE_MOUNT_FAILED\n",21,0,0);call(93,3,0,0,0,0);}
 call(221,(long)argv[1],(long)(argv+1),(long)env,0,0);call(93,4,0,0,0,0);
}
