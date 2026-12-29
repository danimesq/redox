#!/usr/bin/env bash
# Validate a production AArch32 ELF before it reaches the QEMU boot lane.
# This catches wrong-target, empty-entry and missing-load-segment artifacts
# before failures become opaque runtime boot timeouts.

set -euo pipefail

usage() {
    echo "Usage: $0 ELF_FILE EVIDENCE_PREFIX" >&2
    exit 2
}

[[ $# -eq 2 ]] || usage
elf_file=$1
evidence_prefix=$2

[[ -s "$elf_file" ]] || {
    echo "ERROR: missing or empty ARMv7 ELF: $elf_file" >&2
    exit 1
}
command -v readelf >/dev/null 2>&1 || {
    echo "ERROR: readelf is required to validate $elf_file" >&2
    exit 1
}

header_file="${evidence_prefix}-header.txt"
program_headers_file="${evidence_prefix}-program-headers.txt"

readelf -h "$elf_file" | tee "$header_file"
grep -Eq 'Class:[[:space:]]+ELF32' "$header_file" || {
    echo "ERROR: $elf_file is not ELF32" >&2
    exit 1
}
grep -Eq 'Machine:[[:space:]]+ARM([[:space:]]|$)' "$header_file" || {
    echo "ERROR: $elf_file is not an ARM ELF" >&2
    exit 1
}

entry_hex="$(awk '/Entry point address:/ { print $4; exit }' "$header_file")"
[[ "$entry_hex" =~ ^0x[[:xdigit:]]+$ ]] || {
    echo "ERROR: could not parse ELF entry point for $elf_file: $entry_hex" >&2
    exit 1
}
entry_value=$((entry_hex))
(( entry_value != 0 )) || {
    echo "ERROR: $elf_file has a null entry point" >&2
    exit 1
}

readelf -lW "$elf_file" | tee "$program_headers_file"
grep -Eq '^[[:space:]]*LOAD[[:space:]]' "$program_headers_file" || {
    echo "ERROR: $elf_file has no PT_LOAD program segment" >&2
    exit 1
}

printf 'ARMV7_ELF_CONTRACT_PASS file=%s entry=%s\n' "$elf_file" "$entry_hex"
