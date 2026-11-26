import pathlib
root=pathlib.Path(__file__).resolve().parents[1]
src=pathlib.Path('/var/tmp/matepad11-kernel4-reference/fs/cifs/Makefile')
old=src.read_text();line='CFLAGS_smb2pdu.o += -fno-builtin-wcslen\n'
if line not in old:src.write_text(old+'\n# Prevent modern clang from emitting a userspace wide-string libcall.\n'+line)
script=root/'work/build_kernel_compilecheck.sh'
text=script.read_text().replace('LD=ld.lld','LD=aarch64-linux-gnu-ld')
script.write_text(text)
