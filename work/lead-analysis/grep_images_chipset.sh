#!/bin/bash
set -u
for base in /var/tmp/w10mnt-vendor /var/tmp/w10mnt-chip_prod /var/tmp/w10mnt-sys_prod; do
  echo "########## $base"
  echo "=== files mentioning chipset_init ==="
  grep -r -a -l 'chipset_init' "$base" 2>/dev/null | head -15
  echo "=== files mentioning lcd_host / lcdscreen / fb0 config ==="
  grep -r -a -l 'lcdscreen\|lcd_host' "$base" 2>/dev/null | head -15
  echo "=== init cfg dirs ==="
  find "$base" -maxdepth 4 -type d -name init 2>/dev/null | head -10
  echo
done
