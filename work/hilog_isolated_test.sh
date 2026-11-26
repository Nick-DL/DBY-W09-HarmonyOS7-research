#!/system/bin/sh
/system/bin/toybox mkdir -p /dev/unix/socket /data/log/hilog /data/log/dict /data/service/el0/public/for-all-app/hilog
/system/bin/toybox timeout -s KILL 5 /hilog_socket_launcher
result=$?
echo HILOG_CHILD_EXIT=$result
/system/bin/toybox ls -l /dev/unix/socket
