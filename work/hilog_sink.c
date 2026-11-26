/* Minimal hilog sink for the private HarmonyOS 7 chroot lab.
 *
 * HarmonyOS components emit logs through libhilog, which tries to connect to
 * the hilogd daemon over /dev/unix/socket/hilogInput (SOCK_DGRAM). When no
 * daemon listens, every message is dropped: "Can't connect to server.
 * Errno: 111". That left RenderService, composer and input completely silent.
 *
 * This program binds the lab's own copy of the hilog sockets inside the same
 * network/mount namespace as the experiment and prints every datagram as one
 * line: "<tag>\t<text>". It does not touch the device's real hilogd: the
 * sockets live under the lab root only.
 *
 * Build (WSL): work/build_hilog_sink.sh
 */
extern long syscall(long, ...);
extern int printf(const char *, ...);
extern int snprintf(char *, unsigned long, const char *, ...);
extern int open(const char *, int, ...);
extern int close(int);
extern long write(int, const void *, unsigned long);
extern char *strncpy(char *, const char *, unsigned long);
extern unsigned long strlen(const char *);
extern void *memset(void *, int, unsigned long);
extern int unlink(const char *);
extern int chmod(const char *, unsigned int);
extern int socket(int, int, int);
extern int bind(int, const void *, unsigned int);
extern int setsockopt(int, int, int, const void *, unsigned int);
extern int recvfrom(int, void *, unsigned long, int, void *, unsigned int *);
extern int select(int, void *, void *, void *, void *);
extern int __libc_start_main(int (*)(int, char **), int, char **, void *, void *, void *);

struct timespec {
    long tv_sec;
    long tv_nsec;
};

extern int clock_gettime(int, struct timespec *);

struct sockaddr_un {
    unsigned short sun_family;
    char sun_path[108];
};

struct timeval {
    long tv_sec;
    long tv_usec;
};

struct fdset {
    unsigned long bits[16];
};

#define AF_UNIX 1
#define SOCK_DGRAM 2
#define SOL_SOCKET 1
#define SO_RCVBUF 8
#define O_WRONLY 1
#define O_CREAT 0x40
#define O_TRUNC 0x200

static int output_fd = 2;
static unsigned long total_messages = 0;

static int bind_dgram(const char *path)
{
    unlink(path);
    int fd = socket(AF_UNIX, SOCK_DGRAM, 0);
    if (fd < 0) return -1;
    int buffer_size = 8 * 1024 * 1024;
    setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &buffer_size, sizeof(buffer_size));
    struct sockaddr_un address;
    memset(&address, 0, sizeof(address));
    address.sun_family = AF_UNIX;
    strncpy(address.sun_path, path, sizeof(address.sun_path) - 1);
    if (bind(fd, &address, sizeof(address)) < 0) {
        close(fd);
        return -1;
    }
    chmod(path, 0666);
    return fd;
}

static int printable(unsigned char c)
{
    return c >= 0x20 && c < 0x7f;
}

/* Compose one line per datagram: first short printable run = tag, longest run
 * = message body. hilog stores both inline after its binary header. */
static void dump_message(const unsigned char *buffer, unsigned long length)
{
    char line[4096];
    unsigned long used = 0;
    const unsigned char *tag = 0;
    unsigned long tag_length = 0;
    const unsigned char *body = 0;
    unsigned long body_length = 0;

    unsigned long i = 0;
    while (i < length) {
        if (!printable(buffer[i])) {
            ++i;
            continue;
        }
        unsigned long start = i;
        while (i < length && printable(buffer[i])) ++i;
        unsigned long run = i - start;
        if (run < 4) continue;
        if (!tag) {
            tag = buffer + start;
            tag_length = run;
        }
        if (run > body_length) {
            body = buffer + start;
            body_length = run;
        }
    }
    if (!body) return;
    if (tag == body) tag_length = 0;

    if (tag_length && tag_length <= 32) {
        unsigned long copy = tag_length < 31 ? tag_length : 31;
        for (unsigned long k = 0; k < copy; ++k) line[used++] = (char)tag[k];
    } else {
        for (unsigned long k = 0; k < 6; ++k) line[used++] = '-';
    }
    line[used++] = '\t';
    unsigned long copy = body_length < sizeof(line) - used - 2 ? body_length : sizeof(line) - used - 2;
    for (unsigned long k = 0; k < copy; ++k) line[used++] = (char)body[k];
    line[used++] = '\n';
    write(output_fd, line, used);
    ++total_messages;
}

static unsigned long now_ms(void)
{
    struct timespec now;
    clock_gettime(1 /* CLOCK_MONOTONIC */, &now);
    return (unsigned long)now.tv_sec * 1000UL + (unsigned long)(now.tv_nsec / 1000000L);
}

static int run(int argc, char **argv)
{
    if (argc < 2) {
        printf("usage: hilog_sink <socket-dir> [seconds] [log-path]\n");
        return 2;
    }
    const char *directory = argv[1];
    unsigned long seconds = 0;
    if (argc > 2) {
        for (const char *p = argv[2]; *p >= '0' && *p <= '9'; ++p)
            seconds = seconds * 10 + (unsigned long)(*p - '0');
    }
    if (seconds == 0) seconds = 120;
    if (argc > 3) {
        int fd = open(argv[3], O_WRONLY | O_CREAT | O_TRUNC, 0666);
        if (fd >= 0) output_fd = fd;
    }

    char path[160];
    const char *names[3] = { "hilogInput", "hilogOutput", "hilogControl" };
    int fds[3] = { -1, -1, -1 };
    for (int i = 0; i < 3; ++i) {
        snprintf(path, sizeof(path), "%s/%s", directory, names[i]);
        fds[i] = bind_dgram(path);
        printf("HIOLOG bind %s fd=%d\n", path, fds[i]);
    }

    unsigned long started = now_ms();
    unsigned char buffer[8192];
    while (now_ms() - started < seconds * 1000UL) {
        struct fdset set;
        memset(&set, 0, sizeof(set));
        int highest = -1;
        for (int i = 0; i < 3; ++i) {
            if (fds[i] < 0) continue;
            unsigned long bit = (unsigned long)fds[i];
            set.bits[bit / 64] |= 1UL << (bit % 64);
            if (fds[i] > highest) highest = fds[i];
        }
        if (highest < 0) return 3;
        struct timeval wait = { 1, 0 };
        int ready = select(highest + 1, (void *)&set, 0, 0, &wait);
        if (ready < 0) {
            struct timeval pause = { 0, 100000 };
            select(0, 0, 0, 0, &pause);
            continue;
        }
        if (ready == 0) continue;
        for (int i = 0; i < 3; ++i) {
            if (fds[i] < 0) continue;
            unsigned long bit = (unsigned long)fds[i];
            if (!(set.bits[bit / 64] & (1UL << (bit % 64)))) continue;
            for (;;) {
                long count = recvfrom(fds[i], buffer, sizeof(buffer), 0x40, 0, 0);
                if (count <= 0) break;
                dump_message(buffer, (unsigned long)count);
            }
        }
    }
    printf("HIOLOG total=%lu\n", total_messages);
    return 0;
}

void runtime_start(unsigned long *stack)
{
    __libc_start_main(run, stack[0], (char **)(stack + 1), 0, 0, 0);
    __builtin_trap();
}