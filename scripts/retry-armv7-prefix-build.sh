#!/usr/bin/env bash
# Retry only prefix failures caused by interrupted Git partial-clone transfers.
set -Eeuo pipefail
root="${ARMV7_PREFIX_ROOT:-$(git rev-parse --show-toplevel)}"
cd "$root"
attempts="${ARMV7_PREFIX_FETCH_ATTEMPTS:-3}"
backoff="${ARMV7_PREFIX_BACKOFF_SECONDS:-15}"
log="${ARMV7_PREFIX_LOG:-armv7-prefix.log}"
[[ "$attempts" =~ ^[1-9][0-9]*$ ]] || { echo "ARMV7_PREFIX_RETRY_FAIL: invalid attempts" >&2; exit 2; }
[[ "$backoff" =~ ^[0-9]+$ ]] || { echo "ARMV7_PREFIX_RETRY_FAIL: invalid backoff" >&2; exit 2; }
transient='fatal: early EOF|fetch-pack: invalid index-pack output|unexpected disconnect while reading sideband packet|bytes of body are still expected|could not fetch .* from promisor remote|RPC failed; curl [0-9]+|remote end hung up unexpectedly'
last_status=1
for ((attempt=1; attempt<=attempts; attempt++)); do
    attempt_log="${TMPDIR:-/tmp}/armv7-prefix-attempt-${attempt}-$$.log"
    echo "ARMV7_PREFIX_ATTEMPT: ${attempt}/${attempts} (HTTP/1.1, max 2 Git requests)"
    set +e
    GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=http.version GIT_CONFIG_VALUE_0=HTTP/1.1 \
    GIT_CONFIG_KEY_1=http.maxRequests GIT_CONFIG_VALUE_1=2 \
      PODMAN_BUILD=0 PREFIX_BINARY=0 SKIP_CHECK_TOOLS=1 FSTOOLS_NO_MOUNT=1 \
      COOKBOOK_MAKE_JOBS=2 make -j1 ARCH=armv7 prefix 2>&1 \
      | tee "$attempt_log" | tee -a "$log"
    status="${PIPESTATUS[0]}"
    set -e
    last_status="$status"
    if (( status == 0 )); then
        echo "ARMV7_PREFIX_BUILD_PASS: attempt ${attempt}"
        exit 0
    fi
    if ! grep -Eiq "$transient" "$attempt_log"; then
        echo "ARMV7_PREFIX_RETRY_STOP: non-network failure (exit ${status})" >&2
        exit "$status"
    fi
    if (( attempt == attempts )); then
        echo "ARMV7_PREFIX_RETRY_EXHAUSTED: ${attempts} attempts; last exit ${status}" >&2
        exit "$status"
    fi
    echo "ARMV7_PREFIX_RETRY_NETWORK_FAILURE: interrupted Git transfer on attempt ${attempt}" >&2
    echo "ARMV7_PREFIX_RETRY_CLEANUP: removing only unpromoted source.tmp clones" >&2
    find recipes -type d -name source.tmp -prune -print -exec rm -rf -- {} +
    sleep "$((backoff * attempt))"
done
exit "$last_status"
