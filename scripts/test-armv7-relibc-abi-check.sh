#!/usr/bin/env bash
# Isolated regression test for the ARMv7 GCC/Relibc ABI diagnostic wrapper.
set -euo pipefail

repo_root=$(cd "$(dirname "$0")/.." && pwd)
checker="$repo_root/scripts/check-armv7-relibc-abi.sh"
abi_source="$repo_root/scripts/armv7-relibc-abi.c"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

sysroot="$work/sysroot"
mkdir -p "$sysroot/include/sys" "$sysroot/lib"
for header in sys/types.h sys/stat.h time.h unistd.h stdint.h; do
    mkdir -p "$sysroot/include/$(dirname "$header")"
    : > "$sysroot/include/$header"
done
for library in libc.a libc.so crt0.o libm.a; do
    printf '%s\n' "fixture $library" > "$sysroot/lib/$library"
done

mock_gcc="$work/mock-armv7-gcc"
cat > "$mock_gcc" <<'MOCK'
#!/usr/bin/env bash
set -u
printf 'MOCK_GCC_STDOUT_SENTINEL\n'
printf 'MOCK_GCC_STDERR_SENTINEL\n' >&2
exit "${MOCK_GCC_EXIT_CODE:-0}"
MOCK
chmod +x "$mock_gcc"

# Success path: arguments and both output streams must be preserved verbatim.
if ! bash "$checker" "$mock_gcc" "$sysroot" "$abi_source" "$work/success/armv7-relibc-abi"; then
    printf 'success-path isolated ABI checker test failed\n' >&2
    exit 1
fi
printf 'MOCK_GCC_STDOUT_SENTINEL\n' > "$work/expected.stdout"
printf 'MOCK_GCC_STDERR_SENTINEL\n' > "$work/expected.stderr"
cmp "$work/expected.stdout" "$work/success/armv7-relibc-abi.stdout"
cmp "$work/expected.stderr" "$work/success/armv7-relibc-abi.stderr"
grep -Fxq '0' "$work/success/armv7-relibc-abi.exit-code"
grep -Fq -- "--sysroot=$(realpath -e "$sysroot")" "$work/success/armv7-relibc-abi.command"
grep -Fq -- "-isystem $(realpath -e "$sysroot")/include" "$work/success/armv7-relibc-abi.command"
grep -Fxq "sysroot_include=$(realpath -e "$sysroot")/include" "$work/success/armv7-relibc-abi.txt"
grep -Fxq "sysroot_lib=$(realpath -e "$sysroot")/lib" "$work/success/armv7-relibc-abi.txt"
grep -Fxq 'ARMV7_RELIBC_PUBLIC_ABI_PASS' "$work/success/armv7-relibc-abi.txt"
grep -Fxq 'target_gcc_exists=yes' "$work/success/armv7-relibc-abi.txt"
grep -Fxq 'target_gcc_executable=yes' "$work/success/armv7-relibc-abi.txt"

# Failure path: keep stdout/stderr and return the compiler's exact nonzero status.
set +e
MOCK_GCC_EXIT_CODE=23 bash "$checker" "$mock_gcc" "$sysroot" "$abi_source" "$work/failure/armv7-relibc-abi" >/dev/null 2>&1
status=$?
set -e
[[ $status -eq 23 ]]
grep -Fxq '23' "$work/failure/armv7-relibc-abi.exit-code"
cmp "$work/expected.stdout" "$work/failure/armv7-relibc-abi.stdout"
cmp "$work/expected.stderr" "$work/failure/armv7-relibc-abi.stderr"

# Preflight path validation: a missing compiler must fail before execution and be recorded.
set +e
bash "$checker" "$work/not-a-compiler" "$sysroot" "$abi_source" "$work/missing/armv7-relibc-abi" >/dev/null 2>&1
status=$?
set -e
[[ $status -eq 2 ]]
grep -Fxq '2' "$work/missing/armv7-relibc-abi.exit-code"
grep -Fq 'does not exist' "$work/missing/armv7-relibc-abi.stderr"

# Guard the Make recipe against another unescaped shell-variable expansion.
python3 - "$repo_root/mk/prefix.mk" <<'PY'
from pathlib import Path
import re
import sys

path = Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
start = text.index("$(PREFIX)/gcc-install:")
next_rule = re.search(r"(?m)^\$\(PREFIX\)/[^\n]*:", text[start + 1 :])
end = start + 1 + next_rule.start() if next_rule else len(text)
block = text[start:end]
for number, line in enumerate(block.splitlines(), start=1):
    if re.search(r"(?<!\$)\$[A-Za-z_]", line):
        raise SystemExit(
            f"unescaped shell variable in gcc-install Make recipe at block line {number}: {line}"
        )
abi_contract = (path.parent.parent / "scripts" / "armv7-relibc-abi.c").read_text(encoding="utf-8")
required_contracts = [
    '_Static_assert(sizeof(off_t) == 8',
    '_Static_assert(sizeof(time_t) == 8',
    '_Static_assert(sizeof(ino_t) == 8',
    '_Static_assert(sizeof(dev_t) == 8',
    '_Static_assert(sizeof(nlink_t) == 4',
    '_Static_assert(sizeof(blksize_t) == 4',
    '_Static_assert(sizeof(blkcnt_t) == 8',
]
missing = [contract for contract in required_contracts if contract not in abi_contract]
if missing:
    raise SystemExit(f"ARMv7 public type ABI assertions missing: {missing}")
if "scripts/check-armv7-relibc-abi.sh" not in block:
    raise SystemExit("gcc-install recipe does not invoke the dedicated ABI checker")
print("ARMV7_RELIBC_ABI_MAKE_EXPANSION_PASS")
PY

printf '%s\n' 'ARMV7_RELIBC_ABI_CHECKER_ISOLATED_TEST_PASS'
