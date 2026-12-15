#!/bin/sh
# Assemble bit-exact winpe-HARMOSX-v1.0.1.iso from v1.0.1 Release assets.
set -eu
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cd "$DIR"

for f in winpe-iso-prefix.bin payload.bin.001 payload.bin.002 payload.bin.003 \
         payload.bin.004 payload.bin.005 payload.bin.006 payload.bin.007 \
         winpe-iso-suffix.bin; do
    if [ ! -f "$f" ]; then
        echo "[ERROR] Missing required file: $f" >&2
        exit 1
    fi
done

echo "Assembling winpe-HARMOSX-v1.0.1.iso (13,553,207,296 bytes)..."
cat winpe-iso-prefix.bin \
    payload.bin.001 payload.bin.002 payload.bin.003 payload.bin.004 \
    payload.bin.005 payload.bin.006 payload.bin.007 \
    winpe-iso-suffix.bin > winpe-HARMOSX-v1.0.1.iso

echo "[OK] winpe-HARMOSX-v1.0.1.iso is ready."
echo "Keep the 'winpe' filename prefix and import directly in Oseasy VM."
