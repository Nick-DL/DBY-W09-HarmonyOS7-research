import pathlib,re
root=pathlib.Path(__file__).resolve().parents[1]
src=(root/'work/samsung-reference/patches/harmonyos6/probes/egl_probe.c').read_text()
src=re.sub(r'^#include.*\n','',src,flags=re.M).replace('int main(void)','static int probe_main(void)')
header='''/* Adapted from the local Samsung reference offscreen probe; AArch64 donor libc ABI. */
#define NULL ((void*)0)
#define RTLD_NOW 2
#define RTLD_GLOBAL 256
extern int printf(const char*,...),puts(const char*);
extern void *dlopen(const char*,int),*dlsym(void*,const char*);
extern char *dlerror(void);
extern int __libc_start_main(int (*)(int,char**,char**),int,char**,void*,void*,void*);
'''
tail='''
static int run(int argc,char **argv,char **envp) {(void)argc;(void)argv;(void)envp;return probe_main();}
void runtime_start(unsigned long *sp) {__libc_start_main(run,sp[0],(char**)(sp+1),0,0,0);__builtin_trap();}
'''
(root/'work/dby_gpu_probe.c').write_text(header+src+tail)
