#!/bin/bash
set -u
L=/var/tmp/w10sys/system/lib64/init/autorun/libkickdog.z.so
llvm-objdump -d --no-show-raw-insn --start-address=0x811c --stop-address=0x8500 "$L" 2>/dev/null | head -220
