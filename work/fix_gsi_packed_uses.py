import pathlib,re,difflib
src=pathlib.Path('/var/tmp/matepad11-kernel4-reference'); patch=[]
for name in ['include/linux/msm_gsi.h','drivers/platform/msm/gsi/gsi.h','drivers/platform/msm/gsi/gsi.c']:
 p=src/name; old=p.read_text()
 # Attributes remain on every definition. Attribute-before-tag on uses
 # confuses this kernel's genksyms parser; the type is already packed.
 new=re.sub(r'\b(struct|union) __packed (\w+)(?=\s+[*\w])',r'\1 \2',old)
 patch.extend(difflib.unified_diff(old.splitlines(True),new.splitlines(True),fromfile='a/'+name,tofile='b/'+name))
 p.write_text(new)
pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/kernel-patches/0003-gsi-packed-type-uses.patch').write_text(''.join(patch))
