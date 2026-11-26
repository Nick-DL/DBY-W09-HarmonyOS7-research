import pathlib,difflib
root=pathlib.Path(__file__).resolve().parents[1];src=pathlib.Path('/var/tmp/matepad11-kernel4-reference');patch=[]
for name in ['drivers/platform/msm/gsi/gsi.c','include/linux/msm_gsi.h','net/unix/garbage.c']:
 p=src/name;old=p.read_text()
 if name.endswith('garbage.c'):new=old.replace('EXPORT_SYMBOL(unix_gc_lock);\n','')
 else:
  # Keep the union definition packed. Only remove redundant attributes at uses.
  new=old.replace('union __packed gsi_channel_scratch val','union gsi_channel_scratch val').replace('union __packed gsi_channel_scratch *val','union gsi_channel_scratch *val')
 if new!=old:
  patch.extend(difflib.unified_diff(old.splitlines(True),new.splitlines(True),fromfile='a/'+name,tofile='b/'+name));p.write_text(new)
(root/'work/kernel-patches/0002-export-build-fixes.patch').write_text(''.join(patch))
