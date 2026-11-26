/* compile/link smoke test for ftrace_probe_section.h (host-side only) */
#include "ftrace_probe_section.h"

static void ft_test_use(void)
{
    ftrace_probe_init();
    ftrace_probe_attach(1234);
    ftrace_probe_mark("SMOKE");
    ft_status("smoke", 1);
}

void _start(void)
{
    ft_test_use();
    for (;;) { }
}
