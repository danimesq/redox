#!/usr/bin/env bash
# Fail before the first libc++ compile if chrono.cpp loses Redox/POSIX macros.
set -euo pipefail

: "${ARMV7_LIBCXX_RECIPE:?ARMV7_LIBCXX_RECIPE is unset}"
: "${ARMV7_LIBCXX_BUILD:?ARMV7_LIBCXX_BUILD is unset}"
: "${ARMV7_LIBCXX_NINJA:?ARMV7_LIBCXX_NINJA is unset}"

if [[ "${1:-}" != "install" ]]; then
    echo "ARMV7_LIBCXX_PREBUILD_GATE: validating chrono.cpp compile command"
    python3 "${ARMV7_LIBCXX_RECIPE}/check_armv7_libcxx_posix_flags.py" \
        "${ARMV7_LIBCXX_BUILD}/compile_commands.json"
fi

exec "${ARMV7_LIBCXX_NINJA}" "$@"
