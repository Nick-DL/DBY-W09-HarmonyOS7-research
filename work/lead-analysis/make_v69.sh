#!/bin/bash
# v69 = v68 + overlay override: /system/etc/param/ohos.para "const.sandbox=enable"
#   -> "const.sandbox=disable". Hypothesis: H7 init adjusts service pathArgs to the
#   (not yet created) sandbox root, so stat() fails and services are marked INVALID.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v68.c" "$H/h7_preinit_v69.c"
python3 - "$H/h7_preinit_v69.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

anchor = '''            sys3(SYS_write, cf, (i64)cfg, slen(cfg));'''
idx = s.index(anchor)
# insert after the zz-svc write block closing (find the block end after 'mlog("zz svc cfgs"')
tail_marker = 'mlog("zz svc cfgs", fa * 1000 + fb);'
tidx = s.index(tail_marker)
end = s.index('}', tidx)  # closing brace of the block containing it (first '}')
end = s.index('}', end + 1)  # ensure we are after inner ifs... fall back: find "\n    }\n" after tidx
end = s.index('\n    }\n', tidx)

code = '''
    /* disable H7 sandbox: services' pathArgs are rewritten to a sandbox root that
     * never gets created in our environment -> stat() fails -> SERVICE_ATTR_INVALID */
    {
        int sf = open_rd("/mnt/sysro/system/etc/param/ohos.para");
        if (sf >= 0) {
            sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system", 0755);
            sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/etc", 0755);
            sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/etc/param", 0755);
            int df = open_wr("/mnt/ovl/upper/system/etc/param/ohos.para");
            if (df >= 0) {
                char b[4096];
                i64 total = 0;
                for (;;) {
                    i64 n = sys3(SYS_read, sf, (i64)b, 4000);
                    if (n <= 0) break;
                    b[n] = 0;
                    /* replace the exact token if present in this chunk */
                    const char *needle = "const.sandbox=enable";
                    int found = 0;
                    for (i64 i = 0; i + 20 <= n; i++) {
                        int eq = 1;
                        for (int k = 0; k < 20; k++) {
                            if (b[i + k] != needle[k]) { eq = 0; break; }
                        }
                        if (eq) {
                            b[i + 13] = 'd';
                            b[i + 14] = 'i';
                            b[i + 15] = 's';
                            b[i + 16] = 'a';
                            b[i + 17] = 'b';
                            b[i + 18] = 'l';
                            b[i + 19] = 'e';
                            found = 1;
                            break;
                        }
                    }
                    sys3(SYS_write, df, (i64)b, n);
                    total += n;
                    if (total > 1024 * 1024) break;
                }
                sys1(SYS_fsync, df);
                sys1(SYS_close, df);
                mlog("ohos.para rewritten bytes", total);
            }
            sys1(SYS_close, sf);
        }
    }
'''
s = s[:end] + code + s[end:]
p.write_text(s)
print("v69 written")
PY
grep -n 'ohos.para rewritten\|const.sandbox=enable' "$H/h7_preinit_v69.c" | head
