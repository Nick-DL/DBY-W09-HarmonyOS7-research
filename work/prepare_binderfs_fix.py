import pathlib,subprocess,difflib,hashlib,json
root=pathlib.Path(__file__).resolve().parents[1]
src=pathlib.Path('/var/tmp/matepad11-kernel4-reference/drivers/android/binderfs.c')
old=src.read_text()
needle='\tinode->i_gid = info->root_gid;\n\n\tdevice->binderfs_inode = inode;'
assert old.count(needle)==1
new=old.replace(needle,'\tinode->i_gid = info->root_gid;\n\n\trefcount_set(&device->ref, 1);\n\tdevice->binderfs_inode = inode;')
patch=''.join(difflib.unified_diff(old.splitlines(True),new.splitlines(True),fromfile='a/drivers/android/binderfs.c',tofile='b/drivers/android/binderfs.c'))
dest=root/'work/kernel-patches';dest.mkdir(exist_ok=True)
(dest/'0001-binderfs-control-refcount.patch').write_text(patch)
check=subprocess.run(['patch','--dry-run','-p1','-d',str(src.parents[2]),'-i',str(dest/'0001-binderfs-control-refcount.patch')],capture_output=True,text=True)
record=dict(source_sha256=hashlib.sha256(old.encode()).hexdigest(),patched_sha256=hashlib.sha256(new.encode()).hexdigest(),dry_run_exit=check.returncode,dry_run_output=check.stdout+check.stderr)
(root/'outputs/wki-donor-audit/binderfs-fix-check.json').write_text(json.dumps(record,indent=2))
print(record)
assert check.returncode==0
