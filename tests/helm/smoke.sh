#!/usr/bin/env bash
# Smoke test for helm/justfile against the fixture chart in tests/helm/chart.
# Runs in a throwaway copy so nothing ends up in the repo.
#
#   KUBE_CONTEXT=kind-xxjust-test CHART_REGISTRY=localhost:5000/charts tests/helm/smoke.sh
#
# Needs just and helm. Optional parts:
#   KUBE_CONTEXT     cluster recipes (install, upgrade, rollback, test, ...); skipped when unset
#   CHART_REGISTRY   push to an OCI registry (plain HTTP, e.g. registry:2 on localhost); skipped when unset
#   sops, age-keygen SOPS values files; skipped when missing unless REQUIRE_SOPS=yes
#   RUN_SCANNERS=yes also run trivy, checkov and docs (containers, slow)
# kubeconform runs in a container, so CONTAINER_ENGINE (podman or docker) must work.
set -euo pipefail

repo=$(cd "$(dirname "$0")/../.." && pwd)
export NO_COLOR=1 CONFIRM=yes
JUST=${JUST:-just}
CTX=${KUBE_CONTEXT:-}
unset KUBE_CONTEXT
REGISTRY=${CHART_REGISTRY:-}
unset CHART_REGISTRY
export NAMESPACE=${NAMESPACE:-xxjust-smoke}

work=$(mktemp -d "${TMPDIR:-/tmp}/xxjust-helm-smoke.XXXXXX")
cleanup() {
    if [ -n "$CTX" ] && [ -f "$work/justfile" ]; then
        (cd "$work" && KUBE_CONTEXT="$CTX" "$JUST" uninstall >/dev/null 2>&1) || true
    fi
    rm -rf "$work"
}
trap cleanup EXIT
cp -r "$repo/tests/helm/chart/." "$work/"
cp "$repo/helm/justfile" "$work/justfile"
cd "$work"

step() { printf '\n==> %s\n' "$*"; }
fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}
j() { "$JUST" "$@"; }
jc() { KUBE_CONTEXT="$CTX" "$JUST" "$@"; }

step "core recipes"
j --evaluate RELEASE | grep -cx xxjust-fixture >/dev/null || fail "RELEASE should default to the Chart.yaml name"
j req
j version >version.log
grep -q 'xxJust helm justfile' version.log || fail "version line missing"
j deps
j lint
j template >rendered.yaml
grep -q 'kind: Deployment' rendered.yaml || fail "template did not render the deployment"
j OUT=out template
[ -f out/xxjust-fixture/templates/deployment.yaml ] || fail "template OUT=dir did not write files"
j kubeconform 2>&1 | tee kubeconform.log
grep -q 'Invalid: 0, Errors: 0' kubeconform.log || fail "kubeconform reported problems"
j pre-commit
j package
ls dist/xxjust-fixture-0.1.0.tgz >/dev/null || fail "package did not write dist/xxjust-fixture-0.1.0.tgz"
if [ -n "$REGISTRY" ]; then
    j CHART_REGISTRY="$REGISTRY" HELM_REGISTRY_ARGS="${HELM_REGISTRY_ARGS:---plain-http}" push
    "${HELM_BIN:-helm}" show chart "oci://$REGISTRY/xxjust-fixture" --version 0.1.0 --plain-http | grep -c 'name: xxjust-fixture' >/dev/null ||
        fail "pushed chart not found in the registry"
else
    step "CHART_REGISTRY not set, skipping push"
fi
if [ "${RUN_SCANNERS:-no}" = "yes" ]; then
    # Both report findings on the fixture; checkov then exits 1, so only check that the scans ran
    j trivy >trivy.log 2>&1 || true
    grep -q 'Tests: [0-9]' trivy.log || { cat trivy.log; fail "trivy did not scan the chart"; }
    j checkov >checkov.log 2>&1 || true
    grep -q 'Passed checks: [0-9]' checkov.log || { cat checkov.log; fail "checkov did not scan the chart"; }
    j docs
    grep -q 'xxjust-fixture' README.md || fail "helm-docs did not write README.md"
fi

step "cluster recipes refuse to run without KUBE_CONTEXT"
for recipe in diff dry-run install rollback uninstall status history values manifest test; do
    if j "$recipe" >ctx.log 2>&1; then fail "$recipe ran without KUBE_CONTEXT"; fi
    grep -q 'KUBE_CONTEXT is not set' ctx.log || fail "$recipe: no clear KUBE_CONTEXT error"
done

step "SOPS_DECRYPT=auto with no sops files changes nothing"
j template 2>&1 | tee plain.log >/dev/null
if grep -q 'SOPS' plain.log; then fail "SOPS messages without sops files"; fi

sops_ok=false
if command -v sops >/dev/null 2>&1 && command -v age-keygen >/dev/null 2>&1; then
    sops_ok=true
    step "SOPS encrypted values"
    mkdir -p keys
    age-keygen -o keys/age.txt 2>/dev/null
    recipient=$(grep -o 'age1[0-9a-z]*' keys/age.txt | head -n1)
    printf 'creation_rules:\n  - age: %s\n' "$recipient" >.sops.yaml
    printf 'secret:\n  apiToken: s3cr3t-from-sops\n' >secrets.sops.yaml
    printf 'SOPS_AGE_KEY_FILE=%s\n' "$work/keys/age.txt" >.env
    j sops-encrypt secrets.sops.yaml
    grep -q 's3cr3t-from-sops' secrets.sops.yaml && fail "secrets.sops.yaml is not encrypted"
    if j sops-encrypt secrets.sops.yaml 2>/dev/null; then fail "sops-encrypt accepted an encrypted file"; fi
    j sops-files | grep -c 'secrets.sops.yaml: ok' >/dev/null || fail "sops-files did not report ok"
    j sops-check
    j lint
    token_b64=$(printf 's3cr3t-from-sops' | base64)
    j template >rendered.yaml 2>template.err
    grep -q "$token_b64" rendered.yaml || fail "the decrypted secret did not reach the template"
    grep -q 'holds the decrypted secrets' template.err || fail "missing plain-text warning on template"
    j sops-decrypt secrets.sops.yaml | grep -c 's3cr3t-from-sops' >/dev/null || fail "sops-decrypt failed"

    step "SOPS with a wrong key and SOPS_DECRYPT=true fails clearly"
    age-keygen -o keys/wrong.txt 2>/dev/null
    if SOPS_AGE_KEY_FILE="$work/keys/wrong.txt" SOPS_DECRYPT=true j template >wrong.log 2>&1; then
        fail "template succeeded with the wrong key"
    fi
    grep -q 'could not decrypt secrets.sops.yaml' wrong.log || fail "no clear error for the wrong key"
    if SOPS_AGE_KEY_FILE="$work/keys/wrong.txt" j sops-check >/dev/null 2>&1; then fail "sops-check passed with the wrong key"; fi

    step "SOPS with a wrong key and SOPS_DECRYPT=auto warns and goes on"
    SOPS_AGE_KEY_FILE="$work/keys/wrong.txt" j template >auto.yaml 2>auto.log
    grep -q 'continuing without it' auto.log || fail "no warning with SOPS_DECRYPT=auto"
    grep -q "$token_b64" auto.yaml && fail "secret rendered with the wrong key"

    step "SOPS_DECRYPT=false leaves the files alone"
    SOPS_DECRYPT=false j template >off.yaml 2>&1
    grep -q "$token_b64" off.yaml && fail "secret rendered with SOPS_DECRYPT=false"

    step "no decrypted files are left behind"
    if ls "${XDG_RUNTIME_DIR:-/nonexistent}"/xxjust-sops.* >/dev/null 2>&1; then fail "temp dir left in XDG_RUNTIME_DIR"; fi
elif [ "${REQUIRE_SOPS:-no}" = "yes" ]; then
    fail "sops and age-keygen are required (REQUIRE_SOPS=yes)"
else
    step "sops or age-keygen not installed, skipping the SOPS part"
fi

if [ -n "$CTX" ]; then
    step "cluster recipes on $CTX (namespace $NAMESPACE)"
    jc dry-run >dry.log 2>&1 || { cat dry.log; fail "dry-run failed"; }
    grep -q 'context=' dry.log || fail "dry-run did not print the context line"
    jc install 2>&1 | tee install.log
    grep -q "context=$CTX namespace=$NAMESPACE release=xxjust-fixture" install.log || fail "install did not print the context line"
    jc status | grep -c 'STATUS: deployed' >/dev/null || fail "release not deployed"
    if [ "$sops_ok" = true ]; then
        jc manifest | grep -c "$token_b64" >/dev/null || fail "the SOPS secret did not reach the cluster"
        if grep -q 's3cr3t-from-sops' install.log; then fail "the secret leaked into the install output"; fi
    fi
    jc values >/dev/null
    jc test

    step "diff and upgrade with changed values"
    printf 'message: upgraded by xxJust\n' >values-upgrade.yaml
    export VALUES_FILES="values-upgrade.yaml"
    if "${HELM_BIN:-helm}" plugin list | awk 'NR > 1 {print $1}' | grep -cx diff >/dev/null; then
        jc diff >diff.log 2>&1 || { cat diff.log; fail "diff failed"; }
        grep -q 'upgraded by xxJust' diff.log || fail "diff did not show the changed message"
        if grep -q 's3cr3t-from-sops' diff.log; then fail "the secret leaked into the diff output"; fi
    else
        fail "the helm-diff plugin is not installed"
    fi
    jc install
    jc manifest | grep -c 'upgraded by xxJust' >/dev/null || fail "upgrade did not apply the new values"
    unset VALUES_FILES
    [ "$(jc history | grep -c 'superseded\|deployed')" -eq 2 ] || fail "expected 2 revisions"

    step "rollback"
    jc rollback 1
    jc manifest | grep -c 'hello from xxJust' >/dev/null || fail "rollback did not restore revision 1"
    jc history | grep -c 'Rollback to 1' >/dev/null || fail "history does not show the rollback"
    jc test

    step "uninstall"
    jc uninstall
    if jc status >/dev/null 2>&1; then fail "release still there after uninstall"; fi
else
    step "KUBE_CONTEXT not set, skipping the cluster recipes"
fi

step "hook-install"
git init -q .
j hook-install
grep -q "just --justfile justfile pre-commit" .git/hooks/pre-commit || fail "hook does not run the pre-commit recipe"
[ -x .git/hooks/pre-commit ] || fail "hook is not executable"
if CONFIRM=no j hook-install >hook.log 2>&1; then fail "hook-install overwrote an existing hook without CONFIRM=yes"; fi
j hook-install

step "update-self (release channel, checksum verified)"
rel="$work/release"
mkdir -p "$rel" self
cp justfile self/justfile
sed 's/^JUST_VERSION := ".*"/JUST_VERSION := "99.0.0"/' justfile >"$rel/helm.justfile"
(cd "$rel" && sha256sum helm.justfile >SHA256SUMS)
(cd self && JUST_RELEASE_URL="file://$rel" j update-self)
grep -q '^JUST_VERSION := "99.0.0"' self/justfile || fail "update-self did not install the newer release"
(cd self && JUST_RELEASE_URL="file://$rel" j update-self | grep -c 'Already up to date' >/dev/null) || fail "second update-self should be a no-op"
cp justfile self/justfile
sed 's/^JUST_VERSION := ".*"/JUST_VERSION := "99.0.1"/' justfile >"$rel/helm.justfile"
if (cd self && JUST_RELEASE_URL="file://$rel" j update-self >upd.log 2>&1); then fail "update-self accepted a checksum mismatch"; fi
cmp -s justfile self/justfile || fail "update-self changed the file despite a checksum mismatch"
rm "$rel/SHA256SUMS"
if (cd self && JUST_RELEASE_URL="file://$rel" j update-self >upd.log 2>&1); then fail "update-self worked without SHA256SUMS"; fi
cmp -s justfile self/justfile || fail "update-self changed the file without SHA256SUMS"
if (cd self && UPDATE_CHANNEL=bogus j update-self >upd.log 2>&1); then fail "update-self accepted UPDATE_CHANNEL=bogus"; fi

step "clean"
mkdir -p charts && touch charts/dep-1.0.0.tgz
j OUT=out clean
[ ! -d dist ] || fail "dist/ still there after clean"
[ ! -d out ] || fail "OUT dir still there after clean"
[ -f charts/dep-1.0.0.tgz ] || fail "clean removed charts/*.tgz without CLEAN_DEPS=yes"
j CLEAN_DEPS=yes clean
[ ! -f charts/dep-1.0.0.tgz ] || fail "CLEAN_DEPS=yes did not remove charts/*.tgz"

printf '\nOK: helm smoke test passed with %s\n' "$("${HELM_BIN:-helm}" version --short)"
