/* compile smoke test for input_bringup_section.h (host-side only) */
#include "input_bringup_section.h"

static int ib_smoke(void)
{
    int n = input_bringup_init();
    ib_status("smoke_count", n);
    return n;
}

void _start(void)
{
    ib_smoke();
    for (;;) { }
}
