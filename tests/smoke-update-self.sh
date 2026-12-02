#!/usr/bin/env bash
# update-self against a fake local release (file:// asset URL + SHA256SUMS), for every justfile.
# Checks the happy path, no downgrade, the import stub and that every checksum problem fails closed.
#
#   tests/smoke-update-self.sh
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
export NO_COLOR=1
JUST=${JUST:-just}

work=$(mktemp -d "${TMPDIR:-/tmp}/xxjust-update.XXXXXX")
trap 'rm -rf "$work"' EXIT

step() { printf '\n==> %s\n' "$*"; }
fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}
ver() { grep '^JUST_VERSION := ' "$1" | sed 's/.*"\(.*\)"/\1/'; }
release() {
    # release VERSION: publish every justfile as VERSION into $work/rel
    rm -rf "$work/rel"
    mkdir -p "$work/rel"
    for c in "${components[@]}"; do
        sed "s/^JUST_VERSION := \".*\"/JUST_VERSION := \"$1\"/" "$repo/$c/justfile" >"$work/rel/$c.justfile"
    done
    (cd "$work/rel" && sha256sum ./*.justfile | sed 's#  \./#  #' >SHA256SUMS)
}
expect_fail() {
    local what="$1"
    shift
    if "$@" >"$work/out.log" 2>&1; then fail "$what: update-self succeeded"; fi
    grep -q "$what" "$work/out.log" || fail "expected '$what' in: $(cat "$work/out.log")"
}

components=()
for c in terraform docker helm; do
    if [ -f "$repo/$c/justfile" ]; then components+=("$c"); fi
done
current=$(ver "$repo/terraform/justfile")
export JUST_RELEASE_URL="file://$work/rel"

for c in "${components[@]}"; do
    step "$c"
    mkdir -p "$work/$c"
    f="$work/$c/justfile"
    u() { "$JUST" --justfile "$f" update-self; }

    release 99.0.0
    cp "$repo/$c/justfile" "$f"
    u
    [ "$(ver "$f")" = 99.0.0 ] || fail "$c was not updated"
    u >"$work/out.log"
    grep -q 'Already up to date' "$work/out.log" || fail "$c: same version was not a no-op"

    release 0.0.1
    cp "$repo/$c/justfile" "$f"
    u >"$work/out.log"
    grep -q 'Already up to date' "$work/out.log" || fail "$c: older release was not ignored"
    [ "$(ver "$f")" = "$current" ] || fail "$c was downgraded"

    release 99.0.0
    echo '# tampered' >>"$work/rel/$c.justfile"
    expect_fail "Checksum mismatch" u
    [ "$(ver "$f")" = "$current" ] || fail "$c changed after a checksum mismatch"

    release 99.0.0
    grep -v " $c.justfile\$" "$work/rel/SHA256SUMS" >"$work/sums" || true
    mv "$work/sums" "$work/rel/SHA256SUMS"
    expect_fail "SHA256SUMS has no entry" u

    release 99.0.0
    rm "$work/rel/SHA256SUMS"
    expect_fail "Could not download SHA256SUMS" u
    [ "$(ver "$f")" = "$current" ] || fail "$c changed without SHA256SUMS"

    expect_fail "UPDATE_CHANNEL must be" env UPDATE_CHANNEL=nightly "$JUST" --justfile "$f" update-self

    release 99.0.0
    UPDATE_CHANNEL=master JUST_REPOSITORY="file://$work/rel/$c.justfile" "$JUST" --justfile "$f" update-self >"$work/out.log"
    grep -q 'no checksum' "$work/out.log" || fail "$c: master channel did not warn"
    [ "$(ver "$f")" = 99.0.0 ] || fail "$c: master channel did not update"
done

step "import stub updates the imported file"
mkdir -p "$work/stub/vendor"
cp "$repo/docker/justfile" "$work/stub/vendor/docker.justfile"
printf "import 'vendor/docker.justfile'\n" >"$work/stub/justfile"
release 99.0.0
"$JUST" --justfile "$work/stub/justfile" update-self
[ "$(ver "$work/stub/vendor/docker.justfile")" = 99.0.0 ] || fail "imported file was not updated"
grep -q "^import 'vendor/docker.justfile'$" "$work/stub/justfile" || fail "stub was overwritten"

printf '\nOK: update-self smoke test passed for %s\n' "${components[*]}"
