#!/bin/bash
# Add legacy SETCRTC+SETPLANE fallback path (Android-style two halves) to fb_screen.h.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H" <<'PY'
import pathlib, sys
d = pathlib.Path(sys.argv[1])
s = (d / "fb_screen.h").read_text()
legacy = (d / "drm_legacy_section.h").read_text()

# 1) struct field
s = s.replace('    int cur;\n    int next;\n};', '    int cur;\n    int next;\n    int legacy;\n};', 1)

# 2) insert legacy section before debug marker
marker = '/* ---------------- SDE/DRM debug dump ---------------- */'
idx = s.index(marker)
s = s[:idx] + legacy + "\n" + s[idx:]

# 3) props-missing -> legacy instead of fail
old = '''    if (!st->crtc_prop_active || !st->crtc_prop_mode || !st->conn_prop_crtc) {
        mlog("drm2 props missing", 0);
        sys1(SYS_close, fd);
        return -1;
    }'''
new = '''    if (!st->crtc_prop_active || !st->crtc_prop_mode || !st->conn_prop_crtc) {
        mlog("drm2 props missing -> legacy", 1);
        st->legacy = 1;
    }'''
assert old in s
s = s.replace(old, new, 1)

# 4) skip plane enumeration in legacy mode and use legacy setup after FBs
old2 = '''    if (drm2_enum_planes(st, ncrtc, crtcs, crtc_idx) != 0) { sys1(SYS_close, fd); return -1; }'''
new2 = '''    if (!st->legacy) {
        if (drm2_enum_planes(st, ncrtc, crtcs, crtc_idx) != 0) { sys1(SYS_close, fd); return -1; }
    }'''
assert old2 in s
s = s.replace(old2, new2, 1)

old3 = '''    if (drm2_try_pairs(st, st->fb_id[0]) != 0) {
        mlog("drm2 no plane pair", 0);
        sys1(SYS_close, fd);
        return -1;
    }'''
new3 = '''    if (st->legacy) {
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
assert old3 in s
s = s.replace(old3, new3, 1)

# 5) frame commit handles legacy
old4 = '''static void fb_drm_commit2(struct fb_drm_state2 *st) {
    struct drm_atomic_req r;
    drm2_req_init(&r);
    drm2_req_obj(&r, st->crtc_id);
    drm2_req_prop(&r, st->crtc_prop_active, 1);
    drm2_req_obj(&r, st->conn_id);
    drm2_req_prop(&r, st->conn_prop_crtc, (unsigned long long)st->crtc_id);
    drm2_plane_config(st, &r, st->plane_a, st->fb_id[st->next], 0, 0);
    drm2_plane_config(st, &r, st->plane_b, st->fb_id[st->next], 1, 0);
    int ret = drm2_commit(st->fd, &r, 0);
    if (ret != 0) mlog("drm2 commit ret", ret);
    st->cur = st->next;
    st->next = 1 - st->next;
}'''
new4 = '''static void fb_drm_commit2(struct fb_drm_state2 *st) {
    if (st->legacy) {
        int r1 = fb_drm_legacy_setplane(st, st->plane_a, st->fb_id[st->next], 0);
        int r2 = fb_drm_legacy_setplane(st, st->plane_b, st->fb_id[st->next], 1);
        if (r1 != 0 || r2 != 0) mlog("drm2 legacy flip ret", (i64)r1 * 100 + r2);
    } else {
        struct drm_atomic_req r;
        drm2_req_init(&r);
        drm2_req_obj(&r, st->crtc_id);
        drm2_req_prop(&r, st->crtc_prop_active, 1);
        drm2_req_obj(&r, st->conn_id);
        drm2_req_prop(&r, st->conn_prop_crtc, (unsigned long long)st->crtc_id);
        drm2_plane_config(st, &r, st->plane_a, st->fb_id[st->next], 0, 0);
        drm2_plane_config(st, &r, st->plane_b, st->fb_id[st->next], 1, 0);
        int ret = drm2_commit(st->fd, &r, 0);
        if (ret != 0) mlog("drm2 commit ret", ret);
    }
    st->cur = st->next;
    st->next = 1 - st->next;
}'''
assert old4 in s
s = s.replace(old4, new4, 1)
(d / "fb_screen.h").write_text(s)
print("legacy fallback installed")
PY
grep -n 'fb_drm_legacy_setup\|legacy ready\|legacy mode' "$H/fb_screen.h" | head
