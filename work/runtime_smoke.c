/* AArch64 LP64 musl ABI declarations; no host libc headers. */
typedef unsigned long size_t;
typedef unsigned long pthread_t;
extern int __libc_start_main(int (*)(int,char **,char **),int,char **,void (*)(void),void (*)(void),void (*)(void));
extern long write(int,const void *,size_t);
extern void *malloc(size_t);
extern void free(void *);
extern int snprintf(char *,size_t,const char *,...);
extern int pthread_create(pthread_t *,const void *,void *(*)(void *),void *);
extern int pthread_join(pthread_t,void **);
extern int *__errno_location(void);
struct timespec {long tv_sec,tv_nsec;};
extern int clock_gettime(int,struct timespec *);
static void report(const char *s) {size_t n=0;while(s[n])n++;write(1,s,n);}
static void *worker(void *arg) { *__errno_location()=37; return arg; }
static int main_test(int argc,char **argv,char **envp) {
 (void)argv;(void)envp;
 report("CRT_MAIN_OK\n");
 if(argc<1)return 10;
 char *p=malloc(65536);if(!p)return 11;
 for(int i=0;i<65536;i++)p[i]=(char)(i%127);
 for(int i=0;i<65536;i++)if(p[i]!=(char)(i%127))return 12;
 free(p);report("MALLOC_FREE_OK\n");
 char out[64];int n=snprintf(out,sizeof(out),"FORMAT_%d_%s\n",42,"OK");
 if(n!=13)return 13;write(1,out,(size_t)n);
 struct timespec t;if(clock_gettime(1,&t)||t.tv_sec<0)return 14;
 report("MONOTONIC_CLOCK_OK\n");
 pthread_t thread;void *value=0;int marker=42;
 *__errno_location()=23;
 int rc=pthread_create(&thread,0,worker,&marker);
 if(rc){n=snprintf(out,sizeof(out),"PTHREAD_CREATE_ERROR_%d\n",rc);write(1,out,n);return 15;}
 if(pthread_join(thread,&value)||value!=&marker||*__errno_location()!=23)return 16;
 report("PTHREAD_JOIN_TLS_OK\n");
 return 0;
}
void runtime_start(unsigned long *sp) {
 __libc_start_main(main_test,(int)sp[0],(char **)(sp+1),0,0,0);
 __builtin_trap();
}
