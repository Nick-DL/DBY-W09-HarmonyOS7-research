#!/bin/bash
# Locate the OpenHarmony param driver in the official gitee kernel repos.
set -u
OUT=/var/tmp/oh-param-src
mkdir -p "$OUT"
api() { timeout 30 curl -s "$1"; }
for repo in kernel_linux_5.10 kernel_linux_4.19 kernel_linux_5.15; do
  echo "=== repo openharmony/$repo ==="
  info=$(api "https://gitee.com/api/v5/repos/openharmony/$repo")
  echo "$info" | head -c 300; echo
  branch=$(echo "$info" | python3 -c 'import sys,json
try:
    d=json.load(sys.stdin); print(d.get("default_branch",""))
except Exception: print("")' 2>/dev/null)
  echo "default_branch=[$branch]"
  [ -z "$branch" ] && continue
  for path in "drivers/char/param" "drivers/char/param/param.c" "include/uapi/linux/param.h"; do
    echo "--- $path"
    api "https://gitee.com/api/v5/repos/openharmony/$repo/contents/$path?ref=$branch" \
      | head -c 500; echo
  done
done
