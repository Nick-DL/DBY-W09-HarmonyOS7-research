#!/bin/bash
# Patch fb_screen.h: pick CRTC manually via encoder.possible_crtcs (crtc_id is 0
# when nothing is attached yet, as in continuous-splash boot).
set -eu
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/fb_screen.h
python3 - "$F" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

old_start = '    int found = 0;\n    for (int i = 0; i < nconn && !found; i++) {'
old_end = '    if (!found) { mlog("drm no connected", 0); sys1(SYS_close, fd); return -1; }'
i = s.index(old_start)
j = s.index(old_end, i)
new = '''    int found = 0;
    mlog("drm count_crtcs", (i64)res.count_crtcs);
    mlog("drm count_conns", (i64)res.count_connectors);
    /* pass 1: prefer a connected DSI connector; pass 2: any connected one */
    for (int pass = 0; pass < 2 && !found; pass++) {
        for (int i = 0; i < nconn && !found; i++) {
            struct drm_mode_get_connector c;
            for (i64 k = 0; k < (i64)sizeof(c); k++) ((char *)&c)[k] = 0;
            c.connector_id = conns[i];
            c.modes_ptr = (unsigned long long)(i64)modes;
            c.count_modes = 32;
            c.encoders_ptr = (unsigned long long)(i64)conn_encs;
            c.count_encoders = 8;
            i64 rc = fb_drm_ioctl(fd, DRM_IOCTL_MODE_GETCONNECTOR, &c);
            if (rc != 0) continue;
            mlog("drm conn id/type/conn/modes", (i64)c.connector_id);
            mlog("  type", (i64)c.connector_type);
            mlog("  conn", (i64)c.connection);
            mlog("  modes", (i64)c.count_modes);
            if (c.connection != DRM_MODE_CONNECTED || c.count_modes == 0) continue;
            if (pass == 0 && c.connector_type != DRM_MODE_CONNECTOR_DSI) continue;
            mlog("drm use conn", (i64)c.connector_id);
            unsigned int enc_id = c.encoder_id;
            if (!enc_id && c.count_encoders > 0) enc_id = conn_encs[0];
            unsigned int crtc_sel = 0;
            if (enc_id) {
                struct drm_mode_get_encoder e;
                for (i64 k = 0; k < (i64)sizeof(e); k++) ((char *)&e)[k] = 0;
                e.encoder_id = enc_id;
                i64 re = fb_drm_ioctl(fd, DRM_IOCTL_MODE_GETENCODER, &e);
                mlog("drm enc ret", re);
                mlog("drm enc possible_crtcs", (i64)e.possible_crtcs);
                mlog("drm enc crtc", (i64)e.crtc_id);
                crtc_sel = e.crtc_id;
                if (!crtc_sel) {
                    for (int idx = 0; idx < ncrtc; idx++) {
                        if (e.possible_crtcs & (1u << idx)) { crtc_sel = crtcs[idx]; break; }
                    }
                }
            }
            if (!crtc_sel && ncrtc > 0) {
                mlog("drm fallback crtc0", 1);
                crtc_sel = crtcs[0];
            }
            if (!crtc_sel) continue;
            mlog("drm use crtc", (i64)crtc_sel);
            st->crtc_id = crtc_sel;
            st->conn_id = c.connector_id;
            {
                char *dst = (char *)&st->mode;
                char *srcm = (char *)&modes[0];
                for (i64 k = 0; k < (i64)sizeof(st->mode); k++) dst[k] = srcm[k];
            }
            mlog("drm mode hdisplay", (i64)st->mode.hdisplay);
            mlog("drm mode vdisplay", (i64)st->mode.vdisplay);
            found = 1;
        }
    }
'''
s = s[:i] + new + s[j:]
p.write_text(s)
print("fb_screen.h CRTC selection patched")
PY
grep -n 'possible_crtcs\|pass 1\|drm use crtc' "$F" | head
