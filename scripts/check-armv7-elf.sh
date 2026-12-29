#!/usr/bin/env bash
# Capture ELF headers, PT_LOAD entries and ARM ABI attributes, then validate
# the exact role-specific loader/kernel/userspace contract.
set -euo pipefail
if [[ $# -ne 2 ]]; then
    echo "Usage: $0 ELF_FILE EVIDENCE_PREFIX" >&2
    exit 2
fi
elf=$1
prefix=$2
[[ -s "$elf" ]] || { echo "ERROR: missing ELF: $elf" >&2; exit 1; }
case "$prefix" in
    armv7-kernel) role=kernel ;;
    armv7-production-loader) role=qemu-loader ;;
    armv7-h3-production-loader) role=h3-loader ;;
    armv7-orbital) role=userspace ;;
    *) echo "ERROR: unknown ARMv7 ELF evidence prefix: $prefix" >&2; exit 2 ;;
esac
readelf -h "$elf" | tee "$prefix-header.txt"
readelf -lW "$elf" | tee "$prefix-program-headers.txt"
readelf -A "$elf" | tee "$prefix-attributes.txt"
python3 "$(dirname "$0")/check-armv7-elf.py" "$elf" "$role" --evidence "$prefix-contract.json"
