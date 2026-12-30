#!/usr/bin/env bash
# Verify the libc++ compile-command contract runs before Ninja build starts.
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
recipe_dir="$repo_root/recipes/dev/llvm-rt21"
wrapper="$recipe_dir/ninja-armv7-libcxx-checked.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/build"
cat > "$work/mock-ninja" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$NINJA_CALL_LOG"
printf 'MOCK_NINJA_INVOKED: %s\n' "$*"
MOCK
chmod +x "$work/mock-ninja"

export ARMV7_LIBCXX_RECIPE="$recipe_dir"
export ARMV7_LIBCXX_BUILD="$work/build"
export ARMV7_LIBCXX_NINJA="$work/mock-ninja"
export NINJA_CALL_LOG="$work/ninja.calls"

cat > "$work/build/compile_commands.json" <<'JSON'
[
  {
    "directory": "/tmp/llvm-build",
    "file": "/tmp/llvm-build/libcxx/src/chrono.cpp",
    "command": "clang++ --target=armv7-unknown-redox -D__redox__ -D_POSIX_C_SOURCE=200809L -std=c++23 -c chrono.cpp"
  }
]
JSON

# The guard must report success before the mock compiler driver is entered.
output="$("$wrapper" -j2 2>&1)"
printf '%s\n' "$output"
gate_line="$(grep -n 'ARMV7_LIBCXX_TARGET_COMPILE_PASS' <<<"$output" | cut -d: -f1)"
ninja_line="$(grep -n 'MOCK_NINJA_INVOKED' <<<"$output" | cut -d: -f1)"
[[ -n "$gate_line" && -n "$ninja_line" && "$gate_line" -lt "$ninja_line" ]]
grep -Fxq -- '-j2' "$NINJA_CALL_LOG"

# Missing Redox identity must stop the build before Ninja gets called.
rm -f "$NINJA_CALL_LOG"
cat > "$work/build/compile_commands.json" <<'JSON'
[
  {
    "directory": "/tmp/llvm-build",
    "file": "/tmp/llvm-build/libcxx/src/chrono.cpp",
    "command": "clang++ --target=armv7-unknown-redox -D_POSIX_C_SOURCE=200809L -std=c++23 -c chrono.cpp"
  }
]
JSON
set +e
failure_output="$("$wrapper" -j2 2>&1)"
failure_status=$?
set -e
[[ "$failure_status" -ne 0 ]]
grep -Fq -- '-D__redox__' <<<"$failure_output"
[[ ! -e "$NINJA_CALL_LOG" ]]

# cookbook_cmake's install invocation must bypass the build-only guard.
rm -f "$work/build/compile_commands.json"
install_output="$("$wrapper" install -j2 2>&1)"
printf '%s\n' "$install_output"
grep -Fq 'MOCK_NINJA_INVOKED: install -j2' <<<"$install_output"
! grep -Fq 'ARMV7_LIBCXX_PREBUILD_GATE' <<<"$install_output"
grep -Fxq 'install -j2' "$NINJA_CALL_LOG"

printf '%s\n' 'ARMV7_LIBCXX_PREBUILD_GATE_TEST_PASS'
