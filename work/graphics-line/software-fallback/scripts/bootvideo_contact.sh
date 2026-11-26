#!/bin/bash
set -eu
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/assets
cd "$A"
rm -rf sheet && mkdir -p sheet
ffmpeg -v error -i cust_bootvideo.mp4 -vf "select='not(mod(n\,40))',scale=560:368,tile=4x3" -frames:v 1 sheet/contact.png
ls -la sheet
