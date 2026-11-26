extern long write(int, const void *, unsigned long);
extern void _exit(int) __attribute__((noreturn));
void _start(void) {
    static const char msg[]="H7_DONOR_LIBC_WRITE_OK\n";
    long n=write(1,msg,sizeof(msg)-1);
    _exit(n==(long)(sizeof(msg)-1)?0:1);
}
