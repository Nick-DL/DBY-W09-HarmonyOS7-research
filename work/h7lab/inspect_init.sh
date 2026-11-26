#!/bin/bash
I=/var/tmp/w10sys/system/bin/init
echo "=== file ==="
ls -l "$I"; file "$I"
echo "=== symbols matching selinux/loadpolicy ==="
readelf -Ws "$I" 2>/dev/null | grep -iE 'selinux|loadpolic|policy' | head -20
echo "=== all symbols count / first 20 FUNC ==="
readelf -Ws "$I" 2>/dev/null | awk '$4=="FUNC"{print $2, $3, $8}' | head -20
echo "=== strings offsets for marker ==="
grep -abo 'main, load_policy failed' "$I" | head -3
grep -abo 'loadSelinuxPolicy' "$I" | head -3
grep -abo 'preLoadSelinuxPolicy' "$I" | head -3
echo "=== program headers (vaddr/offset mapping) ==="
readelf -lW "$I" 2>/dev/null | head -30
