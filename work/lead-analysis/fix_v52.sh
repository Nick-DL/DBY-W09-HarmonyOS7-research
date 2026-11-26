#!/bin/bash
set -eu
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/h7_preinit_v52.c
python3 - "$F" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
start = s.index('                        char cp[64];')
end = s.index('                        int cf = open_rd(cp);')
new = '''                        char cp[64];
                        int c = 0;
                        const char *pre = "/proc/";
                        while (*pre) cp[c++] = *pre++;
                        {
                            char nb[16]; int ni = 0;
                            i64 q2 = pid;
                            if (q2 == 0) nb[ni++] = '0';
                            while (q2 > 0) { nb[ni++] = (char)('0' + (q2 % 10)); q2 /= 10; }
                            while (ni > 0) cp[c++] = nb[--ni];
                        }
                        {
                            const char *suf = "/comm";
                            while (*suf) cp[c++] = *suf++;
                        }
                        cp[c] = 0;
'''
s = s[:start] + new + s[end:]
p.write_text(s)
print("killer path fixed")
PY
grep -n 'char cp\[64\]' "$F" | head
