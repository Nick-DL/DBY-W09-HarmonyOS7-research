/* Brief, read-only user-stack snapshots of this project's own RS process. */
extern "C" long syscall(long,...);
extern "C" int printf(const char*,...);
extern "C" int snprintf(char*,unsigned long,const char*,...);
extern "C" int fflush(void*);
extern "C" long strtol(const char*,char**,int);
extern "C" int __libc_start_main(int(*)(int,char**),int,char**,void*,void*,void*);
struct Registers { unsigned long x[31],sp,pc,pstate; };
struct IoVec { void *base; unsigned long size; };
static void textfile(const char *path)
{
    long fd=syscall(56,-100,path,0,0);if(fd<0)return;
    char b[4096];long n;fflush(nullptr);while((n=syscall(63,fd,b,sizeof(b)))>0)syscall(64,1,b,n);syscall(57,fd);
}
static void snapshot(long tid)
{
    char path[96],name[80]{};
    snprintf(path,sizeof(path),"/proc/%ld/comm",tid);
    long fd=syscall(56,-100,path,0,0);
    if(fd>=0){syscall(63,fd,name,sizeof(name)-1);syscall(57,fd);}
    for(char *c=name;*c;c++)if(*c=='\n')*c=0;
    printf("SNAP_THREAD tid=%ld name=%s\n",tid,name);fflush(nullptr);
    if(syscall(117,16,tid,0,0)<0){printf("SNAP_ATTACH_FAILED tid=%ld\n",tid);return;}
    int status=0;
    if(syscall(260,tid,&status,0x40000000UL,0,0)<0){syscall(117,17,tid,0,0);return;}
    Registers regs{};IoVec io{&regs,sizeof(regs)};
    if(syscall(117,0x4204,tid,1,&io)==0){
        printf("SNAP_CALLER pc=%lx lr=%lx fp=%lx\n",regs.pc,regs.x[30],regs.x[29]);
        unsigned long fp=regs.x[29];
        for(unsigned i=0;i<10&&fp;i++){
            unsigned long w[2];IoVec local{w,sizeof(w)},remote{(void*)fp,sizeof(w)};
            if(syscall(270,tid,&local,1,&remote,1,0)!=sizeof(w))break;
            printf("SNAP_FRAME depth=%u lr=%lx\n",i,w[1]);
            if(w[0]<=fp||w[0]-fp>0x100000)break;
            fp=w[0];
        }
    }
    syscall(117,17,tid,0,0);fflush(nullptr);
}
static int run(int argc,char **argv)
{
    if(argc!=2)return 2;long pid=strtol(argv[1],nullptr,10);if(pid<2)return 2;
    char path[96];snprintf(path,sizeof(path),"/proc/%ld/task",pid);
    long fd=syscall(56,-100,path,0x4000,0);if(fd<0)return 3;
    long tids[256];unsigned count=0;char b[8192];long n;
    while((n=syscall(61,fd,b,sizeof(b)))>0){
        long off=0;
        while(off<n){
            struct Entry { unsigned long ino;long off;unsigned short len;unsigned char type;char name[1]; } *entry=(Entry*)(b+off);
            if(!entry->len||off+entry->len>n)break;
            long tid=0;bool valid=true;for(char *c=entry->name;*c;c++){if(*c<'0'||*c>'9'){valid=false;break;}tid=tid*10+(*c-'0');}
            if(valid&&tid>0&&count<256)tids[count++]=tid;
            off+=entry->len;
        }
    }
    syscall(57,fd);
    for(unsigned i=0;i<count;i++)snapshot(tids[i]);
    printf("SNAP_MAPS pid=%ld threads=%u\n",pid,count);
    snprintf(path,sizeof(path),"/proc/%ld/maps",pid);textfile(path);
    return 0;
}
extern "C" void runtime_start(unsigned long *s){__libc_start_main(run,s[0],(char**)(s+1),nullptr,nullptr,nullptr);__builtin_trap();}
