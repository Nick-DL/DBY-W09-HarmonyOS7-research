#!/usr/bin/env python3
"""Add the missing fs/hmfs build-system wiring to the DBY 4.19.157 tree.

DBY 4.0 ships fs/hmfs but neither sources fs/hmfs/Kconfig nor adds hmfs/ to
fs/Makefile, so CONFIG_HMFS_FS cannot be selected at all. This is the only
source change needed for a 4.19 build feasibility test (the Kconfig dependency
on MAS_UNISTORE_PRESERVE is satisfied by the in-tree block/MAS feature).

Used by port_h7_dby419.py; kept separate so the wiring can be reviewed and
reused independently.
"""
from pathlib import Path
import sys

SRC = Path(sys.argv[1] if len(sys.argv) > 1 else '/var/tmp/matepad11-kernel4-h7src')


def main():
    fs_make = SRC / 'fs/Makefile'
    s = fs_make.read_text()
    if 'obj-$(CONFIG_HMFS_FS)' not in s:
        marker = 'obj-$(CONFIG_F2FS_FS)\t\t+= f2fs/\n'
        assert marker in s, 'f2fs Makefile marker not found'
        s = s.replace(marker, marker + 'obj-$(CONFIG_HMFS_FS)\t\t+= hmfs/\n')
        fs_make.write_text(s)

    fs_kconfig = SRC / 'fs/Kconfig'
    s = fs_kconfig.read_text()
    if 'fs/hmfs/Kconfig' not in s:
        assert s.rstrip().endswith('endmenu'), 'unexpected fs/Kconfig tail'
        s = s.rstrip()[:-len('endmenu')] + 'source "fs/hmfs/Kconfig"\n\nendmenu\n'
        fs_kconfig.write_text(s)
    print('fs/hmfs wiring added')


if __name__ == '__main__':
    main()
