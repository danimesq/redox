#!/usr/bin/env bash
# Verify that CMake probes pass through and the real LLVM runtimes build is gated.
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
recipe_dir="$repo_root/recipes/dev/llvm-rt21"
wrapper="$recipe_dir/ninja-armv7-libcxx-checked.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/build/CMakeFiles/CMakeScratch/TryCompile-123"
cat > "$work/mock-ninja" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$NINJA_CALL_LOG"
printf 'MOCK_NINJA_INVOKED: %s\n' "$*"
MOCK
chmod +x "$work/mock-ninja"

export ARMV7_LIBCXX_RECIPE="$recipe_dir"
export ARMV7_LIBCXX_NINJA="$work/mock-ninja"
export NINJA_CALL_LOG="$work/ninja.calls"

# CMake's version probe must work before any build directory exists.
version_output="$("$wrapper" --version)"
grep -Fq 'MOCK_NINJA_INVOKED: --version' <<<"$version_output"
rm -f "$NINJA_CALL_LOG"

# Ninja's own metadata-maintenance tools must pass through without a compile DB.
output="$("$wrapper" -C "$work/build/CMakeFiles/CMakeScratch/TryCompile-123" -t recompact 2>&1)"
grep -Fq 'bypassing Ninja tool command' <<<"$output"
grep -Fq 'MOCK_NINJA_INVOKED:' <<<"$output"
grep -Fq -- '-t recompact' "$NINJA_CALL_LOG"
rm -f "$NINJA_CALL_LOG"

output="$("$wrapper" -C "$work/build/CMakeFiles/CMakeScratch/TryCompile-123" -t restat build.ninja 2>&1)"
grep -Fq 'bypassing Ninja tool command' <<<"$output"
grep -Fq 'MOCK_NINJA_INVOKED:' <<<"$output"
grep -Fq -- '-t restat build.ninja' "$NINJA_CALL_LOG"
rm -f "$NINJA_CALL_LOG"

# CMake's compiler ABI probes can invoke a normal Ninja build in CMakeScratch.
# That isolated build also has no runtime compile database and must pass through.
output="$("$wrapper" -C "$work/build/CMakeFiles/CMakeScratch/TryCompile-123" -j2 2>&1)"
grep -Fq 'bypassing CMake compiler probe' <<<"$output"
grep -Fq 'MOCK_NINJA_INVOKED:' <<<"$output"
rm -f "$NINJA_CALL_LOG"

cat > "$work/build/compile_commands.json" <<'JSON'
[
  {
    "directory": "/tmp/llvm-build",
    "file": "/tmp/llvm-project/libcxx/src/chrono.cpp",
    "command": "clang++ --target=armv7-unknown-redox -D__redox__ -D_POSIX_C_SOURCE=200809L -std=c++23 -c chrono.cpp"
  }
]
JSON

# The actual nested runtimes build must validate its compile database first.
output="$("$wrapper" -C "$work/build" -j2 2>&1)"
printf '%s\n' "$output"
gate_line="$(grep -n 'ARMV7_LIBCXX_TARGET_COMPILE_PASS' <<<"$output" | cut -d: -f1)"
ninja_line="$(grep -n 'MOCK_NINJA_INVOKED' <<<"$output" | cut -d: -f1)"
[[ -n "$gate_line" && -n "$ninja_line" && "$gate_line" -lt "$ninja_line" ]]
grep -Fxq -- '-C '"$work/build"' -j2' "$NINJA_CALL_LOG"

# Missing Redox identity must stop the real nested build before Ninja runs.
rm -f "$NINJA_CALL_LOG"
cat > "$work/build/compile_commands.json" <<'JSON'
[
  {
    "directory": "/tmp/llvm-build",
    "file": "/tmp/llvm-project/libcxx/src/chrono.cpp",
    "command": "clang++ --target=armv7-unknown-redox -D_POSIX_C_SOURCE=200809L -std=c++23 -c chrono.cpp"
  }
]
JSON
set +e
failure_output="$("$wrapper" -C "$work/build" -j2 2>&1)"
failure_status=$?
set -e
[[ "$failure_status" -ne 0 ]]
grep -Fq -- '-D__redox__' <<<"$failure_output"
[[ ! -e "$NINJA_CALL_LOG" ]]

# Fail closed if the real nested build has no compile database.
rm -f "$work/build/compile_commands.json"
set +e
missing_output="$("$wrapper" -C "$work/build" -j2 2>&1)"
missing_status=$?
set -e
[[ "$missing_status" -ne 0 ]]
grep -Fq 'missing nested runtime compile database' <<<"$missing_output"
[[ ! -e "$NINJA_CALL_LOG" ]]

printf '%s\n' 'ARMV7_LIBCXX_PREBUILD_GATE_TEST_PASS'
