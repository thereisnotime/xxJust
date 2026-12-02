#!/usr/bin/env bash
# Held-lock test for `just unlock` against the http backend fixture in tests/terraform-lock.
# A real apply takes the lock and is killed with SIGKILL, which leaves a stale lock behind (like a
# crashed CI job). `unlock` must find the lock ID on its own and remove it; `unlock ID` too.
#
#   TF_BIN=terraform tests/smoke-unlock.sh
#   TF_BIN=tofu tests/smoke-unlock.sh
#
# Needs just, TF_BIN, python3, curl and jq. LOCK_PORT picks the state server port (default 18089).
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
: "${TF_BIN:?set TF_BIN=terraform or TF_BIN=tofu}"
export TF_BIN NO_COLOR=1 TF_IN_AUTOMATION=1
JUST=${JUST:-just}
port=${LOCK_PORT:-18089}
base="http://127.0.0.1:$port"
export TF_HTTP_ADDRESS="$base/state" TF_HTTP_LOCK_ADDRESS="$base/lock" TF_HTTP_UNLOCK_ADDRESS="$base/lock"

work=$(mktemp -d "${TMPDIR:-/tmp}/xxjust-unlock.XXXXXX")
pids=()
cleanup() {
    for pid in "${pids[@]}"; do kill "$pid" 2>/dev/null || true; done
    rm -rf "$work"
}
trap cleanup EXIT
cp -r "$repo/tests/terraform-lock/." "$work/"
cp "$repo/terraform/justfile" "$work/justfile"
cd "$work"

step() { printf '\n==> %s\n' "$*"; }
fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}
j() { "$JUST" "$@"; }
lock_status() { curl -s -o /dev/null -w '%{http_code}' "$base/lock"; }

python3 state_server.py "$port" 2>server.log &
pids+=("$!")
for _ in $(seq 50); do
    curl -s -o /dev/null "$base/lock" && break
    sleep 0.2
done

# Starts an interactive apply that waits for "yes" on a FIFO while it holds the lock, then kills it.
stale_lock() {
    rm -f hold.fifo
    mkfifo hold.fifo
    "$TF_BIN" apply -input=true <hold.fifo >hold.log 2>&1 &
    local holder=$!
    pids+=("$holder")
    exec 9>hold.fifo
    for _ in $(seq 120); do
        [ "$(lock_status)" = 200 ] && grep -q 'Enter a value' hold.log && break
        sleep 0.5
    done
    [ "$(lock_status)" = 200 ] || fail "apply did not take the lock"
    kill -9 "$holder"
    wait "$holder" 2>/dev/null || true
    exec 9>&-
    [ "$(lock_status)" = 200 ] || fail "the lock went away with the holder"
}

step "init against the http backend with $TF_BIN"
j init
j unlock | grep 'No lock found' >/dev/null || fail "unlock found a lock that is not there"

step "unlock auto-detects a stale lock"
stale_lock
if "$TF_BIN" plan -input=false -lock-timeout=0s >/dev/null 2>&1; then fail "plan ran while the state was locked"; fi
if j unlock </dev/null >refused.log 2>&1; then fail "unlock went ahead without confirmation"; fi
[ "$(lock_status)" = 200 ] || fail "unlock removed the lock without confirmation"
CONFIRM=yes j unlock
[ "$(lock_status)" = 204 ] || fail "lock still there after unlock"
"$TF_BIN" plan -input=false -lock-timeout=0s >/dev/null || fail "plan still sees a lock"

step "unlock with an explicit lock ID"
stale_lock
id=$(curl -s "$base/lock" | jq -r .ID)
[ -n "$id" ] && [ "$id" != null ] || fail "could not read the lock ID"
CONFIRM=yes j unlock "$id"
[ "$(lock_status)" = 204 ] || fail "lock still there after unlock $id"

step "apply works again"
TF_AUTO_APPROVE=true j apply
j state | grep terraform_data.locked >/dev/null || fail "apply did not run after unlock"

printf '\nOK: unlock smoke test passed with %s\n' "$TF_BIN"
