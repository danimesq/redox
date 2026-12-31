#!/usr/bin/env bash
# Prove network retries and prove compile errors do not trigger retries.
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
wrapper="$repo/scripts/retry-armv7-prefix-build.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/recipes/dev/llvm21/source.tmp" "$tmp/recipes/dev/rust/source.tmp"
cat > "$tmp/bin/make" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
n=0
[[ -f "$STATE" ]] && n="$(cat "$STATE")"
n=$((n+1)); printf '%s\n' "$n" > "$STATE"
[[ "${GIT_CONFIG_VALUE_0:-}" == "HTTP/1.1" ]]
[[ "${GIT_CONFIG_VALUE_1:-}" == "2" ]]
if (( n == 1 )); then echo 'fatal: early EOF' >&2; exit 2; fi
[[ ! -e "$ROOT/recipes/dev/llvm21/source.tmp" ]]
[[ ! -e "$ROOT/recipes/dev/rust/source.tmp" ]]
echo MOCK_PREFIX_BUILD_PASS
MOCK
chmod +x "$tmp/bin/make"
export PATH="$tmp/bin:$PATH" STATE="$tmp/count" ROOT="$tmp"
export ARMV7_PREFIX_ROOT="$tmp" ARMV7_PREFIX_LOG="$tmp/prefix.log"
export ARMV7_PREFIX_FETCH_ATTEMPTS=3 ARMV7_PREFIX_BACKOFF_SECONDS=0
"$wrapper" 2>&1 | tee "$tmp/wrapper.log"
[[ "$(cat "$STATE")" == 2 ]]
grep -Fq ARMV7_PREFIX_RETRY_NETWORK_FAILURE "$tmp/wrapper.log"
grep -Fq ARMV7_PREFIX_BUILD_PASS "$tmp/wrapper.log"

cat > "$tmp/bin/make" <<'MOCK'
#!/usr/bin/env bash
n=0; [[ -f "$STATE" ]] && n="$(cat "$STATE")"
n=$((n+1)); printf '%s\n' "$n" > "$STATE"
echo 'fatal: compiler configuration failed' >&2
exit 42
MOCK
chmod +x "$tmp/bin/make"
printf '0\n' > "$STATE"
mkdir -p "$tmp/recipes/dev/llvm21/source.tmp"
set +e
"$wrapper" > "$tmp/non-network.log" 2>&1
status=$?
set -e
[[ "$status" == 42 ]]
[[ "$(cat "$STATE")" == 1 ]]
[[ -d "$tmp/recipes/dev/llvm21/source.tmp" ]]
grep -Fq ARMV7_PREFIX_RETRY_STOP "$tmp/non-network.log"
echo ARMV7_PREFIX_NETWORK_RETRY_TEST_PASS
