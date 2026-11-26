#!/bin/bash
# Instrument property enumeration failures (ds33).
set -eu
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/fb_screen.h
python3 - "$F" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

old = '''    if (drm2_ioctl(fd, DRM_IOCTL_MODE_OBJ_GETPROPERTIES, &gp) != 0) return (unsigned long long)-1;
    int n = (int)gp.count_props;
    if (n > 80) n = 80;
    for (int i = 0; i < n; i++) {
        struct drm_mode_get_property pr;
        for (i64 k = 0; k < (i64)sizeof(pr); k++) ((char *)&pr)[k] = 0;
        pr.prop_id = props[i];
        if (drm2_ioctl(fd, DRM_IOCTL_MODE_GETPROPERTY, &pr) != 0) continue;
        if (str_cmp(pr.name, name) == 0) {'''
new = '''    {
        i64 rr = drm2_ioctl(fd, DRM_IOCTL_MODE_OBJ_GETPROPERTIES, &gp);
        mlog("drm2 objprops ret", rr);
        mlog("drm2 objprops cnt", (i64)gp.count_props);
        mlog("drm2 objprops type", (i64)obj_type);
        if (rr != 0) return (unsigned long long)-1;
    }
    int n = (int)gp.count_props;
    if (n > 80) n = 80;
    for (int i = 0; i < n; i++) {
        struct drm_mode_get_property pr;
        for (i64 k = 0; k < (i64)sizeof(pr); k++) ((char *)&pr)[k] = 0;
        pr.prop_id = props[i];
        i64 rp = drm2_ioctl(fd, DRM_IOCTL_MODE_GETPROPERTY, &pr);
        if (i < 4) { mlog("drm2 getprop ret", rp); mlog("drm2 getprop pid", (i64)pr.prop_id); logboth("drm2 pname: "); logboth(pr.name); logboth("\\n"); }
        if (rp != 0) continue;
        if (str_cmp(pr.name, name) == 0) {'''
assert old in s
s = s.replace(old, new, 1)

# log SET_MASTER ret in init
s = s.replace('    drm2_ioctl(fd, DRM_IOCTL_SET_MASTER, 0);',
              '    { i64 mret = drm2_ioctl(fd, DRM_IOCTL_SET_MASTER, 0); mlog("drm2 master ret", mret); }')
# log planeresources ret
s = s.replace('    if (drm2_ioctl(st->fd, DRM_IOCTL_MODE_GETPLANERESOURCES, &pr) != 0) return -1;',
              '    { i64 rpr = drm2_ioctl(st->fd, DRM_IOCTL_MODE_GETPLANERESOURCES, &pr); mlog("drm2 planeres ret", rpr); mlog("drm2 planeres cnt", (i64)pr.count_planes); if (rpr != 0) return -1; }')
p.write_text(s)
print("instrumented")
PY
grep -n 'drm2 objprops ret\|drm2 master ret\|drm2 planeres ret' "$F" | head
