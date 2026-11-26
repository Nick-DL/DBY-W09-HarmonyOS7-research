cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
LIB=work/composer-probe-root/lib64/libdisplay_composer_hdi_impl_1.5.z.so
aarch64-linux-gnu-objcopy --dump-section .gnu_debugdata=work/hdi.debugdata "$LIB"
xz -dc work/hdi.debugdata > work/hdi.mini
readelf -sW work/hdi.mini | awk '$4=="FUNC" {print $2, $3, $8}' | sort > work/hdi.funcs.txt
wc -l work/hdi.funcs.txt
grep -E 'CreateLayer|SetLayerBuffer|6CommitE|CommitAndGetReleaseFence' work/hdi.funcs.txt | head -10