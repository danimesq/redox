#!/usr/bin/env bash
# Gate the nested LLVM runtimes build after CMake configured its real compile DB.
set -euo pipefail

: "${ARMV7_LIBCXX_RECIPE:?ARMV7_LIBCXX_RECIPE is unset}"
: "${ARMV7_LIBCXX_NINJA:?ARMV7_LIBCXX_NINJA is unset}"

# CMake probes Ninja's version before it has generated a build directory.
# Ninja tool subcommands (for example -t recompact/restat) maintain metadata;
# they do not compile runtime sources and must pass through unchanged.
for arg in "$@"; do
    case "$arg" in
        --version|--help|-h)
            exec "${ARMV7_LIBCXX_NINJA}" "$@"
            ;;
        -t)
            echo "ARMV7_LIBCXX_PREBUILD_GATE: bypassing Ninja tool command: $*" >&2
            exec "${ARMV7_LIBCXX_NINJA}" "$@"
            ;;
    esac
done

# CMake uses isolated CMakeScratch/TryCompile projects to identify compilers
# and determine ABI details. They intentionally have no compile_commands.json.
# They are not the LLVM runtimes build and must not be subjected to its gate.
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

case "$build_dir" in
    */CMakeFiles/CMakeScratch/*|*/CMakeFiles/CMakeTmp/*)
        echo "ARMV7_LIBCXX_PREBUILD_GATE: bypassing CMake compiler probe: $build_dir" >&2
        exec "${ARMV7_LIBCXX_NINJA}" "$@"
        ;;
esac

if [[ ! -s "$build_dir/compile_commands.json" ]]; then
    echo "ARMV7_LIBCXX_PREBUILD_GATE: missing nested runtime compile database: $build_dir/compile_commands.json" >&2
    exit 1
fi

echo "ARMV7_LIBCXX_PREBUILD_GATE: validating nested runtimes compile database"
python3 "${ARMV7_LIBCXX_RECIPE}/check_armv7_libcxx_posix_flags.py" \
    "$build_dir/compile_commands.json"

exec "${ARMV7_LIBCXX_NINJA}" "$@"
