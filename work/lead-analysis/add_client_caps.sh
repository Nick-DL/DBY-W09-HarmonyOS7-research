#!/bin/bash
# ds37: enable DRM_CLIENT_CAP_ATOMIC/UNIVERSAL_PLANES before property/atomic usage.
set -eu
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/fb_screen.h
python3 - "$F" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# add DRM_IOW + SET_CLIENT_CAP definitions in the legacy block (after DRM_IOWR define)
anchor = '#define DRM_IOCTL_SET_MASTER DRM_IO(0x1e)'
assert anchor in s
add = '''#define DRM_IOW(nr, type) ((unsigned long)((1U << 30) | ((sizeof(type) & 0x3FFF) << 16) | \\
                                          ((unsigned int)DRM_IOCTL_BASE << 8) | (nr)))
struct drm_set_client_cap {
    unsigned long long capability;
    unsigned long long value;
};
#define DRM_IOCTL_SET_CLIENT_CAP DRM_IOW(0x0d, struct drm_set_client_cap)
#define DRM_CLIENT_CAP_UNIVERSAL_PLANES 2
#define DRM_CLIENT_CAP_ATOMIC 3

''' + anchor
s = s.replace(anchor, add, 1)

# set caps right after SET_MASTER in fb_drm_init2
old = '    { i64 mret = drm2_ioctl(fd, DRM_IOCTL_SET_MASTER, 0); mlog("drm2 master ret", mret); }'
assert old in s
new = old + '''
    {
        struct drm_set_client_cap cap;
        cap.capability = DRM_CLIENT_CAP_UNIVERSAL_PLANES; cap.value = 1;
        i64 c1 = drm2_ioctl(fd, DRM_IOCTL_SET_CLIENT_CAP, &cap);
        cap.capability = DRM_CLIENT_CAP_ATOMIC; cap.value = 1;
        i64 c2 = drm2_ioctl(fd, DRM_IOCTL_SET_CLIENT_CAP, &cap);
        mlog("drm2 cap planes", c1);
        mlog("drm2 cap atomic", c2);
    }'''
s = s.replace(old, new, 1)
p.write_text(s)
print("client caps added")
PY
grep -n 'SET_CLIENT_CAP\|drm2 cap atomic' "$F" | head
