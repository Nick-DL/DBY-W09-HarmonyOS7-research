#!/bin/bash
set -u
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds49/h7-ds.log
ls -l "$F"
echo "H7MLOG count: $(grep -a -c H7MLOG "$F" || true)"
echo "--- strip/binderfs/patch/override/neutralise lines ---"
grep -a -o -E 'strip[^ ]*|binderfs[^ ]*|patch[^ ]*|override[^ ]*|neutralise[^ ]*|mount binderfs' "$F" | head -20
echo "--- first 300 printable bytes ---"
head -c 300 "$F" | tr -c '[:print:]\n' ' '
