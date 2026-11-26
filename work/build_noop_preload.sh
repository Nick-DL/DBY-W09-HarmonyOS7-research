cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
clang --target=aarch64-linux-gnu -fuse-ld=lld -nostdlib -shared -fPIC \
  -fno-builtin -fno-stack-protector -O2 -Wl,-soname,libnoop_preload.so \
  work/libnoop_preload.c -Lwork/loader-test-root/lib64 -l:libc.so \
  -o work/libnoop_preload.so
sha256sum work/libnoop_preload.so