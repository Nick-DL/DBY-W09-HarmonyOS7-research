/*
 * selftest.cpp - DBY display one-frame selftest (freestanding static aarch64).
 *
 * Runs entirely from recovery/preinit: no libc, no H7 libraries. It only
 * needs /dev/dri/card0 with write permission (0666 or uid root).
 *
 * Usage (arguments are optional, defaults shown):
 *   dby_vdi_selftest [--card=/dev/dri/card0] [--seconds=5]
 *                    [--pattern=bars|white|red|green|blue|black]
 *                    [--check]          # open + GETRESOURCES/connector only
 *                    [--check-split]    # inspect atomic plane candidates
 *                    [--no-restore]     # keep our test framebuffer on screen
 *                    [--no-master]      # do not try DRM SET_MASTER
 *
 * Exit codes: 0 OK; 1 open; 2 probe; 3 dumb; 4 map; 5 addfb; 6 setcrtc;
 *             7 save-state; 8 master failed (non fatal); 9 bad args.
 */
#include "drm_backend.h"
#include "drm_uapi.h"
#include "syscalls.h"

namespace {

void puts_raw(const char *s)
{
    dby_write(1, s, dby_strlen(s));
}

void put_hex(uint64_t v)
{
    char buf[19];
    buf[0] = '0';
    buf[1] = 'x';
    for (int i = 0; i < 16; i++) {
        uint64_t nib = (v >> (60 - i * 4)) & 0xF;
        buf[2 + i] = (char)(nib < 10 ? ('0' + nib) : ('a' + nib - 10));
    }
    buf[18] = '\n';
    dby_write(1, buf, 19);
}

void put_dec(uint64_t v)
{
    char buf[24];
    int n = 0;
    if (v == 0) {
        dby_write(1, "0", 1);
        return;
    }
    while (v && n < 23) {
        buf[n++] = (char)('0' + (v % 10));
        v /= 10;
    }
    char out[24];
    for (int i = 0; i < n; i++) {
        out[i] = buf[n - 1 - i];
    }
    dby_write(1, out, (size_t)n);
}

int streq(const char *a, const char *b)
{
    while (*a && *b) {
        if (*a != *b) {
            return 0;
        }
        a++;
        b++;
    }
    return *a == 0 && *b == 0;
}

const char *starts(const char *s, const char *p)
{
    while (*p) {
        if (*s++ != *p++) {
            return nullptr;
        }
    }
    return s;
}

uint64_t parse_num(const char *s)
{
    uint64_t v = 0;
    if (s == nullptr) {
        return 0;
    }
    while (*s >= '0' && *s <= '9') {
        v = v * 10 + (uint64_t)(*s - '0');
        s++;
    }
    return v;
}

/* pattern: 0 bars, 1 white, 2 red, 3 green, 4 blue, 5 black */
void fill_pattern(void *addr, uint32_t w, uint32_t h, uint32_t pitch, int pattern)
{
    if (pattern == 0) {
        dby_drm_fill_bars(addr, w, h, pitch);
        return;
    }
    uint32_t color = 0xFFFFFFFFu;
    switch (pattern) {
        case 1: color = 0xFFFFFFFFu; break;
        case 2: color = 0xFFFF0000u; break;
        case 3: color = 0xFF00FF00u; break;
        case 4: color = 0xFF0000FFu; break;
        case 5: color = 0xFF000000u; break;
        default: color = 0xFFFF00FFu; break;
    }
    unsigned char *base = (unsigned char *)addr;
    for (uint32_t y = 0; y < h; y++) {
        uint32_t *row = (uint32_t *)(base + (size_t)y * pitch);
        for (uint32_t x = 0; x < w; x++) {
            row[x] = color;
        }
    }
}

int pattern_from_name(const char *name)
{
    if (streq(name, "bars")) return 0;
    if (streq(name, "white")) return 1;
    if (streq(name, "red")) return 2;
    if (streq(name, "green")) return 3;
    if (streq(name, "blue")) return 4;
    if (streq(name, "black")) return 5;
    return -1;
}

void b0_exit(void)
{
}

} /* namespace */

extern "C" void _start_c(long argc, char **argv)
{
    const char *card = "/dev/dri/card0";
    long seconds = 5;
    int pattern = 0;
    int check_only = 0;
    int check_split = 0;
    int check_vblank = 0;
    int restore = 1;
    int use_master = 1;

    for (long i = 1; i < argc; i++) {
        const char *a = argv[i];
        const char *v = nullptr;
        if (streq(a, "--check")) {
            check_only = 1;
        } else if (streq(a, "--check-vblank")) {
            check_only = 1;
            check_vblank = 1;
        } else if (streq(a, "--check-split")) {
            check_only = 1;
            check_split = 1;
        } else if (streq(a, "--no-restore")) {
            restore = 0;
        } else if (streq(a, "--no-master")) {
            use_master = 0;
        } else if ((v = starts(a, "--card=")) != nullptr) {
            card = v;
        } else if ((v = starts(a, "--seconds=")) != nullptr) {
            seconds = (long)parse_num(v);
            if (seconds <= 0 || seconds > 120) {
                seconds = 5;
            }
        } else if ((v = starts(a, "--pattern=")) != nullptr) {
            pattern = pattern_from_name(v);
            if (pattern < 0) {
                puts_raw("[dby-vdi-selftest] bad --pattern (bars|white|red|green|blue|black)\n");
                dby_exit(9);
            }
        } else {
            puts_raw("[dby-vdi-selftest] usage: [--card=PATH] [--seconds=N] [--pattern=NAME] "
                     "[--check|--check-split|--check-vblank] [--no-restore] [--no-master]\n");
        }
    }

    puts_raw("[dby-vdi-selftest] start card=");
    puts_raw(card);
    puts_raw(" check=");
    put_dec((uint64_t)check_only);
    puts_raw(" seconds=");
    put_dec((uint64_t)seconds);
    puts_raw(" pattern=");
    put_dec((uint64_t)pattern);
    puts_raw("\n");

    int r = dby_drm_init(card);
    if (r != 0) {
        puts_raw("[dby-vdi-selftest] FAIL open/probe card, ret=");
        put_hex((uint64_t)(int64_t)r);
        puts_raw("[dby-vdi-selftest] minimal env: /dev/dri/card0 exists, mode 0666, "
                 "msm_drm bound, no other DRM master\n");
        dby_exit(1);
    }
    puts_raw("[dby-vdi-selftest] mode=");
    put_dec(dby_drm_width());
    puts_raw("x");
    put_dec(dby_drm_height());
    puts_raw(" refresh=");
    put_dec(dby_drm_refresh());
    puts_raw("\n");

    if (check_only) {
        if (check_split) {
            r = dby_drm_probe_split(DBY_DRM_FORMAT_XRGB8888);
            if (r != 0) {
                puts_raw("[dby-vdi-selftest] FAIL split plane discovery ret=");
                put_hex((uint64_t)(int64_t)r);
                dby_drm_deinit();
                dby_exit(2);
            }
            puts_raw("[dby-vdi-selftest] SPLIT PLANES FOUND\n");
        }
        if (check_vblank) {
            uint32_t prev_sequence = 0;
            uint64_t prev_time = 0;
            for (unsigned sample = 0; sample < 4; ++sample) {
                uint32_t sequence = 0;
                uint64_t timestamp = 0;
                r = dby_drm_wait_vblank(&sequence, &timestamp);
                if (r != 0 || timestamp == 0 ||
                    (sample != 0 && (timestamp <= prev_time || sequence == prev_sequence))) {
                    puts_raw("VBLANK_FAIL rc=");
                    put_hex(static_cast<uint64_t>(static_cast<int64_t>(r)));
                    dby_drm_deinit();
                    dby_exit(10);
                }
                puts_raw("VBLANK sequence=");
                put_dec(sequence);
                puts_raw(" timestamp_ns=");
                put_dec(timestamp);
                puts_raw(" delta_ns=");
                put_dec(sample != 0 ? timestamp - prev_time : 0);
                puts_raw("\n");
                prev_sequence = sequence;
                prev_time = timestamp;
            }
        }
        puts_raw("[dby-vdi-selftest] CHECK OK (no scanout attempted)\n");
        dby_drm_deinit();
        dby_exit(0);
    }

    /* save current CRTC (best effort) */
    int sr = dby_drm_save_state();
    if (sr != 0) {
        puts_raw("[dby-vdi-selftest] warn save-crtc ret=");
        put_hex((uint64_t)(int64_t)sr);
    }
    if (use_master) {
        int mr = dby_drm_set_master();
        if (mr != 0) {
            puts_raw("[dby-vdi-selftest] warn set-master ret=");
            put_hex((uint64_t)(int64_t)mr);
            puts_raw("[dby-vdi-selftest] (if ret=-13/-16 another process holds DRM master; "
                     "stop HWC/recovery UI or use --no-master)\n");
        }
    }

    uint32_t handle = 0;
    uint32_t pitch = 0;
    uint64_t size = 0;
    r = dby_drm_alloc_dumb(dby_drm_width(), dby_drm_height(), 32, &handle, &pitch, &size);
    if (r != 0) {
        puts_raw("[dby-vdi-selftest] FAIL create-dumb ret=");
        put_hex((uint64_t)(int64_t)r);
        dby_exit(3);
    }
    puts_raw("[dby-vdi-selftest] dumb handle=");
    put_dec(handle);
    puts_raw(" pitch=");
    put_dec(pitch);
    puts_raw(" size=");
    put_dec(size);
    puts_raw("\n");

    void *addr = nullptr;
    r = dby_drm_map_dumb(handle, size, &addr);
    if (r != 0 || addr == nullptr) {
        puts_raw("[dby-vdi-selftest] FAIL map-dumb ret=");
        put_hex((uint64_t)(int64_t)r);
        dby_exit(4);
    }
    fill_pattern(addr, dby_drm_width(), dby_drm_height(), pitch, pattern);

    uint32_t fb = 0;
    r = dby_drm_add_fb_dumb(handle, dby_drm_width(), dby_drm_height(), pitch,
                            DBY_DRM_FORMAT_XRGB8888, &fb);
    if (r != 0) {
        puts_raw("[dby-vdi-selftest] FAIL addfb2 ret=");
        put_hex((uint64_t)(int64_t)r);
        dby_exit(5);
    }
    puts_raw("[dby-vdi-selftest] fb=");
    put_dec(fb);
    puts_raw("\n");

    r = dby_drm_set_crtc(fb);
    if (r != 0) {
        puts_raw("[dby-vdi-selftest] FAIL setcrtc ret=");
        put_hex((uint64_t)(int64_t)r);
        puts_raw("[dby-vdi-selftest] (EACCES=-13 => not DRM master; EINVAL=-22 => mode/fb mismatch)\n");
        dby_exit(6);
    }
    puts_raw("[dby-vdi-selftest] OK: pattern on screen for ");
    put_dec((uint64_t)seconds);
    puts_raw("s\n");
    dby_sleep_ms(seconds * 1000L);

    if (restore) {
        int rr = dby_drm_restore_state();
        puts_raw("[dby-vdi-selftest] restore-crtc ret=");
        put_hex((uint64_t)(int64_t)rr);
    }
    dby_munmap(addr, (size_t)size);
    dby_drm_destroy_dumb(handle);
    dby_drm_deinit();
    puts_raw("[dby-vdi-selftest] DONE\n");
    dby_exit(0);
}

/* Entry: sp -> argc, argv[0..] ; capture and jump into C. */
extern "C" void _start_c(long argc, char **argv);
__attribute__((naked, noreturn)) extern "C" void _start()
{
    __asm__ volatile(
        "ldr x0, [sp]\n"      /* argc */
        "add x1, sp, #8\n"    /* argv */
        "b _start_c\n");
}


