#!/bin/bash
# ds38: hybrid display path = legacy SETCRTC modeset, then atomic two-plane
# layout on the already-active CRTC (no MODE_ID/ACTIVE changes -> no full modeset).
set -eu
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/fb_screen.h
python3 - "$F" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) new struct field
s = s.replace('    int cur;\n    int next;\n    int legacy;\n};',
              '    int cur;\n    int next;\n    int legacy;\n    int planes_ok;\n};', 1)

# 2) add try_pairs_nomode helper after drm2_try_pairs
anchor = 'static int fb_drm_init2(struct fb_drm_state2 *st, struct fb_screen *s) {'
idx = s.index(anchor)
helper = '''/* try plane pairs with NO crtc mode/active changes (crtc already active) */
static int drm2_try_pairs_nomode(struct fb_drm_state2 *st, unsigned int fb) {
    for (int a = 0; a < st->nplanes; a++) {
        for (int b = 0; b < st->nplanes; b++) {
            if (a == b) continue;
            struct drm_atomic_req r;
            drm2_req_init(&r);
            drm2_plane_config(st, &r, a, fb, 0, 1);
            drm2_plane_config(st, &r, b, fb, 1, 1);
            int ret = drm2_commit(st->fd, &r, 0);
            if (ret == 0) {
                st->plane_a = a;
                st->plane_b = b;
                mlog("nomode pair ok", (i64)st->planes[a].id * 1000 + st->planes[b].id);
                return 0;
            }
            mlog("nomode pair ret", ret);
        }
    }
    return -1;
}

'''
s = s[:idx] + helper + s[idx:]

# 3) replace the legacy-try block after framebuffer creation with hybrid flow
old = '''    if (st->legacy) {
        if (fb_drm_legacy_setup(st, st->fb_id[0]) != 0) {
            mlog("drm2 legacy setup fail", 0);
            sys1(SYS_close, fd);
            return -1;
        }
        mlog("drm2 legacy ready", 1);
    } else if (drm2_try_pairs(st, st->fb_id[0]) != 0) {
        mlog("drm2 no plane pair", 0);
        sys1(SYS_close, fd);
        return -1;
    }'''
assert old in s
new = '''    /* 1) known-good legacy modeset on fb0 */
    if (fb_drm_legacy_setcrtc(st, &st->mode, st->fb_id[0]) != 0) {
        mlog("drm2 legacy setcrtc fail", 0);
        sys1(SYS_close, fd);
        return -1;
    }
    mlog("drm2 legacy setcrtc ok", 1);
    st->planes_ok = 0;
    /* 2) switch to Android-style two-plane layout via atomic commit
     *    (crtc is already active, so only plane changes are submitted) */
    if (!st->legacy && drm2_enum_planes(st, ncrtc, crtcs, crtc_idx) == 0) {
        if (drm2_try_pairs_nomode(st, st->fb_id[0]) == 0) {
            st->planes_ok = 1;
            mlog("drm2 atomic planes ok", 1);
        } else {
            mlog("drm2 atomic planes fail", 1);
        }
    }
    if (!st->planes_ok) {
        st->legacy = 1;
        mlog("drm2 fallback legacy one plane", 1);
    }'''
s = s.replace(old, new, 1)

# 4) commit2: when planes_ok use plane-only atomic commit
old2 = '''        struct drm_atomic_req r;
        drm2_req_init(&r);
        drm2_req_obj(&r, st->crtc_id);
        drm2_req_prop(&r, st->crtc_prop_active, 1);
        drm2_req_obj(&r, st->conn_id);
        drm2_req_prop(&r, st->conn_prop_crtc, (unsigned long long)st->crtc_id);
        drm2_plane_config(st, &r, st->plane_a, st->fb_id[st->next], 0, 0);
        drm2_plane_config(st, &r, st->plane_b, st->fb_id[st->next], 1, 0);
        int ret = drm2_commit(st->fd, &r, 0);
        if (ret != 0) mlog("drm2 commit ret", ret);'''
new2 = '''        struct drm_atomic_req r;
        drm2_req_init(&r);
        drm2_plane_config(st, &r, st->plane_a, st->fb_id[st->next], 0, 0);
        drm2_plane_config(st, &r, st->plane_b, st->fb_id[st->next], 1, 0);
        int ret = drm2_commit(st->fd, &r, 0);
        if (ret != 0) mlog("drm2 commit ret", ret);'''
assert old2 in s
s = s.replace(old2, new2, 1)
p.write_text(s)
print("hybrid display path installed")
PY
grep -n 'nomode pair ok\|atomic planes ok\|legacy setcrtc ok\|planes_ok' "$F" | head
