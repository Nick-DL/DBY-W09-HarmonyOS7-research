#!/bin/bash
# verify_so.sh — static verification of librtrace.so for the H7/musl environment.
set -u
cd "$(dirname "$0")"
SO=${1:-librtrace.so}
bad=0
echo "== $SO =="
ls -la "$SO"
echo
echo "-- ELF header --"
readelf -h "$SO" | grep -E 'Class|Type|Machine|Entry' | sed 's/^/  /'
echo
echo "-- dynamic section --"
readelf -d "$SO" | sed -n '1,40p' | sed 's/^/  /'
echo
echo "-- NEEDED (must be empty) --"
if readelf -d "$SO" | grep -q NEEDED; then
    echo "  FAIL: DT_NEEDED present"; bad=1
else
    echo "  OK: freestanding, no DT_NEEDED"
fi
echo
echo "-- dynamic symbol table (exported hooks) --"
DYNSYM=$(readelf -sW "$SO" | sed -n "/Symbol table '.dynsym'/,/^\$/p")
echo "$DYNSYM" | sed 's/^/  /'
echo
und=$(echo "$DYNSYM" | awk '$7=="UND" && $8 != "" {print}' | grep -v '^ *0:' | wc -l)
echo "-- undefined dynamic symbols (excluding symbol 0): $und (must be 0) --"
echo "$DYNSYM" | awk '$7=="UND" && $8 != ""' | grep -v '^ *0:' | sed 's/^/    /'
if [ "$und" -ne 0 ]; then echo "  FAIL"; bad=1; else echo "  OK"; fi
echo
echo "-- relocations (musl loader must understand all of these) --"
readelf -rW "$SO" | awk '/R_AARCH64/{print $3}' | sort | uniq -c | sed 's/^/  /'
echo "  detail:"
readelf -rW "$SO" | grep 'R_AARCH64' | sed 's/^/    /'
echo
echo "-- TLS usage (should be none) --"
if readelf -lW "$SO" | grep -q TLS; then echo "  WARN: TLS segment present"; else echo "  OK: no TLS segment"; fi
echo
echo "-- .init_array (constructor must be registered via RELATIVE reloc) --"
readelf -SW "$SO" | grep -E '\.init_array|\.ctors' | sed 's/^/  /'
if readelf -rW "$SO" | grep 'R_AARCH64_RELATIVE' | grep -qi 'init_array\|296a8\|0x296a8'; then
    echo "  (see relocation detail above; entry is filled at load time)"
fi
echo
echo "-- stack flags --"
readelf -lW "$SO" | grep -E 'GNU_STACK|GNU_RELRO' | sed 's/^/  /'
echo
if readelf -d "$SO" | grep -q TEXTREL; then echo "  FAIL: TEXTREL"; bad=1; else echo "  OK: no TEXTREL"; fi
echo
if [ "$bad" -eq 0 ]; then echo "VERDICT: PASS"; else echo "VERDICT: FAIL"; exit 1; fi
