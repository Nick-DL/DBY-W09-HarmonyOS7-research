from pathlib import Path
p = Path(r"D:\MatePad11\HarmonyOS7-DBY-W09\work\run_samgr_permission_device.sh")
s = p.read_bytes().replace(b"\r\n", b"\n").decode()
anchor = '''    "$helper" -b "${spec%%:*}" "$target"
done

mount -t proc'''
replacement = '''    "$helper" -b "${spec%%:*}" "$target"
done

# adb push does not preserve the executable bit on some staging paths; bind
# mounts inherit the source inode mode, so enforce it before any chroot exec.
chmod 0755 "$root/system/bin/samgr" "$root/h7_samgr_identity" \\
    "$root/composer_syscalls" 2>/dev/null || true

mount -t proc'''
assert s.count(anchor) == 1, s.count(anchor)
s = s.replace(anchor, replacement)
p.write_bytes(s.encode())
print("patched", len(s))
