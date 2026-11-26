/*
 * fake_svc.c -- host-only stand-in service used by tools/selftest_host.sh.
 *
 * The real runner executes H7 aarch64 binaries inside the device tree; the
 * host self-test cannot do that, so it exercises the exact same runner code
 * (fork/exec, uid/gid/groups, env, cwd "/", stdio redirection, exit-status and
 * /proc sampling) against a tiny x86_64 helper instead.
 *
 * Build targets (see selftest_host.sh):
 *   -DB0_FAKE_MODE=7      print identity/env then exit(7)
 *   -DB0_FAKE_MODE=DAEMON print identity/env, sleep 3s, exit(0)
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/types.h>

#ifndef B0_FAKE_MODE
#define B0_FAKE_MODE 7
#endif

int main(int argc, char **argv)
{
    char cwd[256];
    printf("fake_svc: start\n");
    printf("fake_svc: uid=%d euid=%d gid=%d egid=%d\n",
           (int)getuid(), (int)geteuid(), (int)getgid(), (int)getegid());
    printf("fake_svc: groups_n=%d\n", (int)getgroups(0, NULL));
    if (getcwd(cwd, sizeof(cwd)) != NULL) {
        printf("fake_svc: cwd=%s\n", cwd);
    } else {
        printf("fake_svc: cwd=<error>\n");
    }
    printf("fake_svc: argv0=%s argc=%d\n", argc > 0 ? argv[0] : "?", argc);
    {
        const char *keys[] = {"PATH", "LD_LIBRARY_PATH", "HOME"};
        size_t i;
        for (i = 0; i < sizeof(keys) / sizeof(keys[0]); i++) {
            const char *v = getenv(keys[i]);
            printf("fake_svc: env %s=%s\n", keys[i], v != NULL ? v : "<unset>");
        }
    }
    fflush(stdout);
    fflush(stderr);
#if defined(B0_FAKE_DAEMON)
    printf("fake_svc: daemon sleeping 3s\n");
    fflush(stdout);
    sleep(3);
    printf("fake_svc: daemon done\n");
    fflush(stdout);
    return 0;
#else
    printf("fake_svc: exiting with B0_FAKE_MODE\n");
    fflush(stdout);
    return B0_FAKE_MODE;
#endif
}
