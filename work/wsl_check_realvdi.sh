cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
F=work/userspace-audit/elf/vendor/lib64/libdisplay_composer_vdi_impl.z.so
ls -l "$F"
readelf -dW "$F" | grep -E 'SONAME|NEEDED' | head -10
strings -n 6 "$F" | grep -iE 'dby|kirin|wki|msm|qti|composer' | head -12
echo "=== exports ==="
readelf --dyn-syms -W "$F" | grep -c ' FUNC .*DEFAULT'