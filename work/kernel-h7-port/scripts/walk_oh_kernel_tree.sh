#!/bin/bash
# Walk gitee OpenHarmony kernel_linux_4.19 / 5.10 directory listing to find a
# param driver directory, if it exists in any branch.
set -u
api() { timeout 60 curl -s "$1"; }
for repo in kernel_linux_4.19 kernel_linux_5.10; do
  for branch in master OpenHarmony-4.0-Release OpenHarmony-4.1-Release OpenHarmony-5.0.0-Release OpenHarmony-5.1.0-Release; do
    echo "=== $repo @ $branch ==="
    code=$(api "https://gitee.com/api/v5/repos/openharmony/$repo/branches/$branch" | head -c 120)
    if echo "$code" | grep -q 'Not Found'; then echo '  (no branch)'; continue; fi
    for dir in drivers drivers/char drivers/hw_param drivers/char/param; do
      json=$(api "https://gitee.com/api/v5/repos/openharmony/$repo/contents/$dir?ref=$branch")
      hits=$(echo "$json" | python3 -c '
import sys, json
try:
    d = json.load(sys.stdin)
except Exception:
    print("parse-error"); raise SystemExit
if isinstance(d, dict):
    print("err:", d.get("message", "?")[:60]); raise SystemExit
names = [x.get("name","") for x in d]
ph = [n for n in names if "param" in n.lower() or "beget" in n.lower()]
print("entries=%d hits=%s" % (len(names), ph[:10]))
' 2>/dev/null)
      echo "  /$dir -> $hits"
    done
  done
done
