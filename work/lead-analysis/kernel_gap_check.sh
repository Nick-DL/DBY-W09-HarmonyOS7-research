#!/bin/bash
# Check DBY 4.0 kernel source for OH-specific drivers needed by H7 second stage.
set -u
S=/var/tmp/matepad11-kernel4-reference
echo "=== param driver ==="
ls "$S/drivers/char/" | grep -i param || echo "no drivers/char/param*"
grep -rl "__parameters__" "$S/drivers" "$S/fs" "$S/include" 2>/dev/null | head -10
grep -rn "CONFIG_PARAM" "$S"/drivers/char/Kconfig 2>/dev/null | head
echo "=== hmfs ==="
ls "$S/fs/" | grep -i hmfs || echo "no fs/hmfs"
grep -n "HMFS" "$S/fs/Kconfig" 2>/dev/null | head
echo "=== dma_heap ==="
ls "$S/drivers/dma-buf/" 2>/dev/null
echo "=== access token ==="
ls "$S/drivers/char/" | grep -i access || echo "no access_token"
echo "=== bbox / dsm ==="
ls "$S/drivers/" | head -50
find "$S" -maxdepth 3 -iname '*bbox*' 2>/dev/null | head
echo "=== init boot params / param misc ==="
grep -rn "ohos" "$S/init" 2>/dev/null | head -5
