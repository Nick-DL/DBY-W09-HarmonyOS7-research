#!/bin/bash
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds27
mkdir -p "$OUT"
"$ADB" -s $S shell "su --no-pty -c 'cp /cache/h7-bringup/fb-snap.ppm /data/local/tmp/fb-snap.ppm; chmod 644 /data/local/tmp/fb-snap.ppm; cp /cache/h7-bringup/h7-ds.log /data/local/tmp/h7-ds.log; chmod 644 /data/local/tmp/h7-ds.log; ls -l /data/local/tmp/fb-snap.ppm'" 2>/dev/null | tail -2
