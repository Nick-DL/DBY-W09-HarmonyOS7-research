/* Host-side verification of data/splash_section.h:
 * decodes the RLE into an XRGB8888 buffer exactly like the C path in preinit
 * and writes a PPM; scripts/verify_splash.sh compares it bit-exactly with the
 * Python-generated preview (proving header + decoder agree).
 *
 * Build/run on host:  gcc -O2 -o /tmp/host_splash_test host_splash_test.c
 *                     /tmp/host_splash_test /tmp/splash-out.ppm
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef long long i64;

struct fb_screen {
    char *mem;
    i64 w, h, stride, bpp;
    int scale;
};

static void fb_wr32(char *base, i64 off, unsigned int v)
{
    *(unsigned int *)(base + off) = v;
}

/* stubs: the overlay is not exercised here, but its symbols must resolve */
static void fb_fill(const struct fb_screen *s, i64 x0, i64 y0, i64 x1, i64 y1, unsigned int c)
{
    (void)s; (void)x0; (void)y0; (void)x1; (void)y1; (void)c;
}
static void fb_text(const struct fb_screen *s, i64 x, i64 y, const char *t, unsigned int c)
{
    (void)s; (void)x; (void)y; (void)t; (void)c;
}
static int fb_u2s(char *out, i64 v)
{
    int n = 0;
    char t[24];
    if (v == 0) t[n++] = '0';
    while (v > 0) { t[n++] = (char)('0' + (v % 10)); v /= 10; }
    for (int i = 0; i < n; i++) out[i] = t[n - 1 - i];
    out[n] = 0;
    return n;
}

#include "../data/splash_section.h"

int main(int argc, char **argv)
{
    const char *out = argc > 1 ? argv[1] : "/tmp/splash-out.ppm";
    i64 w = SPLASH_W, h = SPLASH_H, stride = w * 4;
    char *buf = (char *)calloc(1, (size_t)(stride * h));
    if (!buf) return 1;
    struct fb_screen s;
    s.mem = buf;
    s.w = w;
    s.h = h;
    s.stride = stride;
    s.bpp = 32;
    s.scale = 2;
    fb_splash_draw(&s);

    FILE *f = fopen(out, "wb");
    if (!f) return 2;
    fprintf(f, "P6\n%lld %lld\n255\n", (long long)w, (long long)h);
    for (i64 y = 0; y < h; y++) {
        char *row = buf + y * stride;
        for (i64 x = 0; x < w; x++) {
            unsigned int v = *(unsigned int *)(row + x * 4);
            unsigned char rgb[3];
            rgb[0] = (unsigned char)((v >> 16) & 0xff);
            rgb[1] = (unsigned char)((v >> 8) & 0xff);
            rgb[2] = (unsigned char)(v & 0xff);
            fwrite(rgb, 1, 3, f);
        }
    }
    fclose(f);
    printf("decoded %lldx%lld -> %s (rows=%lld, runs=%u)\n",
           (long long)w, (long long)h, out, (long long)SPLASH_H, splash_row_off[SPLASH_H]);
    return 0;
}
