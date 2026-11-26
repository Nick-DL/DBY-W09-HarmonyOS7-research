#!/system/bin/sh
set -e
echo DONOR_SHELL_OK
/system/bin/toybox uname -a
/system/bin/toybox sha256sum /system/bin/toybox
echo DONOR_SHELL_CHILD_EXEC_OK
