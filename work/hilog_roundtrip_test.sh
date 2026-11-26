#!/system/bin/sh
/system/bin/toybox timeout -s KILL 30 /hilog_socket_launcher &
guard=$!
/system/bin/toybox sleep 20
/system/bin/toybox timeout -s KILL 2 /system/bin/hilog -g -t core
/system/bin/toybox timeout -s KILL 2 /system/bin/hilog -G 512K -t core
echo BUFFER_SET_EXIT=$?
/hilog_writer
echo WRITER_EXIT=$?
/system/bin/toybox sleep 3
/system/bin/toybox timeout -s KILL 3 /system/bin/hilog -x -t core
echo READER_EXIT=$?
wait "$guard"
echo DAEMON_GUARD_EXIT=$?
