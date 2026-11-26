#!/bin/bash
# v69 = v68 + overlay override: drop "const.sandbox=..." line from
# /system/etc/param/ohos.para. Hypothesis: H7 init rewrites service pathArgs to a
# sandbox root that never gets created here -> stat() fails -> SERVICE_ATTR_INVALID.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v68.c" "$H/h7_preinit_v69.c"
python3 - "$H/h7_preinit_v69.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

marker = 'mlog("zz svc cfgs", fa * 1000 + fb);'
tidx = s.index(marker)
end = s.index('\n    }\n', tidx) + len('\n    }\n')

code = '''
    /* drop const.sandbox line from ohos.para (H7 sandbox root never created here) */
    {
        int sf = open_rd("/mnt/sysro/system/etc/param/ohos.para");
        if (sf >= 0) {
            static char pbuf[65536];
            i64 n = sys3(SYS_read, sf, (i64)pbuf, 65535);
            sys1(SYS_close, sf);
            if (n > 0) {
                sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system", 0755);
                sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/etc", 0755);
                sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/etc/param", 0755);
                int df = open_wr("/mnt/ovl/upper/system/etc/param/ohos.para");
                if (df >= 0) {
                    i64 out = 0;
                    i64 line_start = 0;
                    for (i64 i = 0; i <= n; i++) {
                        if (i == n || pbuf[i] == '\\n') {
                            int is_sandbox = 0;
                            for (i64 k = line_start; k + 14 <= i; k++) {
                                const char *nd = "const.sandbox=";
                                int eq = 1;
                                for (int m = 0; m < 14; m++) {
                                    if (pbuf[k + m] != nd[m]) { eq = 0; break; }
                                }
                                if (eq) { is_sandbox = 1; break; }
                            }
                            if (!is_sandbox && i > line_start) {
                                sys3(SYS_write, df, (i64)(pbuf + line_start), i - line_start);
                                if (i < n) sys3(SYS_write, df, (i64)"\\n", 1);
                                out += i - line_start;
                            }
                            line_start = i + 1;
                        }
                    }
                    sys1(SYS_fsync, df);
                    sys1(SYS_close, df);
                    mlog("ohos.para filtered bytes", out);
                }
            }
        }
    }
'''
s = s[:end] + code + s[end:]
p.write_text(s)
print("v69 written")
PY
grep -n 'ohos.para filtered\|const.sandbox=' "$H/h7_preinit_v69.c" | head
