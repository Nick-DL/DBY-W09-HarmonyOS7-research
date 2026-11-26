#!/bin/bash
# Extract H7 /system/etc (configs + passwd) and /system/bin/init.cfg evidence
# for service UID mapping used by the DRM master relaxation patch.
set -e
IMG=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base/system.img
OUT=/var/tmp/wki-probe/h7-etc
rm -rf "$OUT"
fsck.erofs --extract="$OUT" --path=/system/etc "$IMG" >/tmp/erofs-etc.log 2>&1
echo "extracted $(find "$OUT" -type f | wc -l) files"
echo "=== passwd (if present) ==="
find "$OUT" -name passwd -o -name 'passwd*' | head
for p in $(find "$OUT" -name 'passwd*' 2>/dev/null); do
  echo "--- $p"; grep -E 'composer|allocator|render|code_sign|access_token|dsmm|graphics' "$p" || true
done
echo "=== cfg entries defining composer_host / allocator_host / render_service ==="
grep -rHnE '"(composer_host|allocator_host|render_service|graphics)"' "$OUT" 2>/dev/null | head -30
echo "=== uids / group files ==="
find "$OUT" -maxdepth 2 -name 'uid*' -o -maxdepth 2 -name '*passwd*' -o -maxdepth 2 -name 'group' | head
