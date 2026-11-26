#!/system/bin/sh
# Re-stage donor images by COPY (not mv) so they do not inherit the fscrypt
# policy of /data/local/tmp. Destination dir must be policy-free.
set -eu
STORE=/data/h7-port-test-store
mkdir -p "$STORE/donor2"
for f in vendor chip_prod sys_prod; do
  if [ -f "$STORE/donor/$f.img" ]; then
    if [ ! -f "$STORE/donor2/$f.img" ]; then
      cp "$STORE/donor/$f.img" "$STORE/donor2/$f.img" || echo "copy $f failed"
    fi
  fi
done
# verify policy of destination (ENODATA = no policy) and hashes
for f in vendor chip_prod sys_prod; do
  echo "--- $f"
  ls -l "$STORE/donor2/$f.img" 2>/dev/null || true
  sha256sum "$STORE/donor2/$f.img" 2>/dev/null || true
done
echo "=== policy probe of store dir (expect ENODATA/-61) ==="
/data/local/tmp/h7-fscrypt-policy-probe "$STORE" 2>/dev/null || echo "probe tool missing"
ls -la "$STORE" 
