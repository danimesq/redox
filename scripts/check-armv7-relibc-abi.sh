#!/usr/bin/env bash
# Validate the ARMv7 GCC/Relibc public C ABI and preserve complete diagnostics.
set -uo pipefail

usage() {
    printf 'Usage: %s COMPILER SYSROOT ABI_SOURCE EVIDENCE_PREFIX\n' "$0" >&2
    exit 2
}

[[ $# -eq 4 ]] || usage
compiler_input=$1
sysroot_input=$2
source_input=$3
evidence_prefix=$4

command_file="${evidence_prefix}.command"
stdout_file="${evidence_prefix}.stdout"
stderr_file="${evidence_prefix}.stderr"
exit_code_file="${evidence_prefix}.exit-code"
report_file="${evidence_prefix}.txt"

mkdir -p "$(dirname "$evidence_prefix")" || exit 2
: > "$stdout_file"
: > "$stderr_file"
: > "$command_file"
rm -f "$exit_code_file" "$report_file"

preflight_failure() {
    local message=$1
    printf '%s\n' "$message" > "$stderr_file"
    printf 'NOT RUN: %s\n' "$message" > "$command_file"
    printf '2\n' > "$exit_code_file"
    printf '%s\n' "$message" >&2
    exit 2
}

# Require a real executable, not merely a path-shaped string.
if [[ ! -e "$compiler_input" ]]; then
    preflight_failure "ARMv7 target_gcc does not exist: $compiler_input"
fi
if [[ ! -f "$compiler_input" || ! -x "$compiler_input" ]]; then
    preflight_failure "ARMv7 target_gcc exists but is not an executable regular file: $compiler_input"
fi
compiler_real=$(realpath -e -- "$compiler_input") || \
    preflight_failure "Cannot resolve ARMv7 GCC compiler path: $compiler_input"
printf 'ARMv7 target_gcc exists: yes (%s)\n' "$compiler_input"
printf 'ARMv7 target_gcc is executable: yes\n'

if [[ ! -d "$sysroot_input" ]]; then
    preflight_failure "ARMv7 Relibc sysroot directory does not exist: $sysroot_input"
fi
sysroot_real=$(realpath -e -- "$sysroot_input") || \
    preflight_failure "Cannot resolve ARMv7 Relibc sysroot path: $sysroot_input"

if [[ ! -f "$source_input" ]]; then
    preflight_failure "ARMv7 Relibc ABI source does not exist: $source_input"
fi
source_real=$(realpath -e -- "$source_input") || \
    preflight_failure "Cannot resolve ARMv7 Relibc ABI source path: $source_input"

# Cookbook's GCC recipe uses --with-native-system-header-dir=/include.
# Relibc's freestanding install therefore has include/ and lib/ directly under
# the GNU target root, not an extra usr/ directory.
for required_dir in include lib; do
    if [[ ! -d "$sysroot_real/$required_dir" ]]; then
        preflight_failure "ARMv7 Relibc sysroot is incomplete: missing $sysroot_real/$required_dir"
    fi
done
for required_header in sys/types.h sys/stat.h time.h unistd.h stdint.h; do
    if [[ ! -f "$sysroot_real/include/$required_header" ]]; then
        preflight_failure "ARMv7 Relibc sysroot is missing public header: include/$required_header"
    fi
done
for required_library in libc.a libc.so crt0.o libm.a; do
    if [[ ! -s "$sysroot_real/lib/$required_library" ]]; then
        preflight_failure "ARMv7 Relibc sysroot is missing library/runtime file: lib/$required_library"
    fi
done

sysroot_include_real=$(realpath -e -- "$sysroot_real/include") || \
    preflight_failure "Cannot resolve sysroot include directory: $sysroot_real/include"
sysroot_lib_real=$(realpath -e -- "$sysroot_real/lib") || \
    preflight_failure "Cannot resolve sysroot library directory: $sysroot_real/lib"

cmd=(
    "$compiler_real"
    "--sysroot=$sysroot_real"
    -isystem
    "$sysroot_include_real"
    -std=gnu11
    -Wall
    -Wextra
    -Werror
    -fsyntax-only
    "$source_real"
)
printf -v printable_command '%q ' "${cmd[@]}"
printf '%s\n' "${printable_command% }" > "$command_file"

printf 'ARMv7 ABI compiler: %s\n' "$compiler_real"
printf 'ARMv7 ABI sysroot: %s\n' "$sysroot_real"
printf 'ARMv7 ABI sysroot include: %s\n' "$sysroot_include_real"
printf 'ARMv7 ABI sysroot library: %s\n' "$sysroot_lib_real"
printf 'ARMv7 ABI compile command: %s\n' "${printable_command% }"

# An if-condition keeps set -e callers from losing the real compiler status.
if "${cmd[@]}" >"$stdout_file" 2>"$stderr_file"; then
    compiler_status=0
else
    compiler_status=$?
fi
printf '%s\n' "$compiler_status" > "$exit_code_file"

printf 'ARMv7 ABI GCC exit code: %s\n' "$compiler_status"
printf '%s\n' '----- ARMv7 ABI GCC stdout (also saved verbatim) -----'
cat "$stdout_file"
printf '%s\n' '----- ARMv7 ABI GCC stderr (also saved verbatim) -----'
cat "$stderr_file"
printf '%s\n' '----- end ARMv7 ABI GCC diagnostics -----'

if [[ $compiler_status -ne 0 ]]; then
    printf 'ARMv7 GCC/Relibc public ABI check failed (exit %s); see %s and %s\n' \
        "$compiler_status" "$stdout_file" "$stderr_file" >&2
    exit "$compiler_status"
fi

{
    printf '%s\n' 'ARMV7_RELIBC_PUBLIC_ABI_PASS'
    printf '%s\n' 'target_gcc_exists=yes'
    printf '%s\n' 'target_gcc_executable=yes'
    printf 'compiler=%s\n' "$compiler_real"
    printf 'sysroot=%s\n' "$sysroot_real"
    printf 'sysroot_include=%s\n' "$sysroot_include_real"
    printf 'sysroot_lib=%s\n' "$sysroot_lib_real"
    printf 'exit_code=%s\n' "$compiler_status"
} > "$report_file"
cat "$report_file"
