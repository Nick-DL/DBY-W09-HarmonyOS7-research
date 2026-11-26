/* Minimal LD_PRELOAD probe: only a constructor, no exported symbols. */
extern long write(int, const void *, unsigned long);

static unsigned long length(const char *text)
{
    unsigned long n = 0;
    while (text[n]) ++n;
    return n;
}

__attribute__((constructor)) static void marker(void)
{
    const char text[] = "NOOPPRELOAD loaded\n";
    write(2, text, length(text));
}