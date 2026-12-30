#!/usr/bin/env bash
# Gate the nested LLVM runtimes build after CMake configured its real compile DB.
set -euo pipefail

: "${ARMV7_LIBCXX_RECIPE:?ARMV7_LIBCXX_RECIPE is unset}"
: "${ARMV7_LIBCXX_NINJA:?ARMV7_LIBCXX_NINJA is unset}"

# CMake asks the selected build tool for its version while configuring.
# Delegate that probe unchanged, without requiring a build directory.
for arg in "$@"; do
    if [[ "$arg" == "--version" ]]; then
        exec "${ARMV7_LIBCXX_NINJA}" "$@"
    fi
done

# CMake's Ninja generator supplies "-C <binary-dir>" for ExternalProject
# sub-builds. Resolve that directory rather than inspecting the outer LLVM
# build's compile database, which does not yet contain runtime compile entries.
build_dir="$PWD"
args=("$@")
for ((index = 0; index < ${#args[@]}; index++)); do
    case "${args[index]}" in
        -C)
            (( index + 1 < ${#args[@]} )) || {
                echo "ARMV7_LIBCXX_PREBUILD_GATE: -C is missing its build directory" >&2
                exit 2
            }
            build_dir="${args[index + 1]}"
            break
            ;;
        -C?*)
            build_dir="${args[index]#-C}"
            break
            ;;
    esac
done

if [[ "$build_dir" != /* ]]; then
    build_dir="$PWD/$build_dir"
fi
if [[ ! -s "$build_dir/compile_commands.json" ]]; then
    echo "ARMV7_LIBCXX_PREBUILD_GATE: missing nested runtime compile database: $build_dir/compile_commands.json" >&2
    exit 1
fi

echo "ARMV7_LIBCXX_PREBUILD_GATE: validating nested runtimes compile database"
python3 "${ARMV7_LIBCXX_RECIPE}/check_armv7_libcxx_posix_flags.py" \
    "$build_dir/compile_commands.json"

exec "${ARMV7_LIBCXX_NINJA}" "$@"
