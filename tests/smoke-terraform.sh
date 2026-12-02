#!/usr/bin/env bash
# Smoke test for terraform/justfile against the provider-free fixture in tests/terraform.
# Runs in a throwaway copy so no state ends up in the repo.
#
#   TF_BIN=terraform tests/smoke-terraform.sh
#   TF_BIN=tofu tests/smoke-terraform.sh
#
# Needs just, TF_BIN, and for the SOPS part sops + age-keygen (skipped with a notice if missing,
# unless REQUIRE_SOPS=yes).
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
: "${TF_BIN:?set TF_BIN=terraform or TF_BIN=tofu}"
export TF_BIN NO_COLOR=1 TF_IN_AUTOMATION=1 CONFIRM=yes
JUST=${JUST:-just}

work=$(mktemp -d "${TMPDIR:-/tmp}/xxjust-smoke.XXXXXX")
trap 'rm -rf "$work"' EXIT
cp -r "$repo/tests/terraform/." "$work/"
cp "$repo/terraform/justfile" "$work/justfile"
cd "$work"

step() { printf '\n==> %s\n' "$*"; }
fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}
j() { "$JUST" "$@"; }

step "basic workflow with $TF_BIN"
j init
j fmt-check
j validate
j plan
[ -f tfplan ] || fail "plan did not write tfplan"
j plan-md >plan.md
grep -q '^| 3 | 0 | 0 | 0 |$' plan.md || fail "plan-md counts are wrong"
# shellcheck disable=SC2016 # the backticks are Markdown
grep -q '^| create | `terraform_data.hello` |$' plan.md || fail "plan-md table is missing terraform_data.hello"
grep -q '<details><summary>Full plan</summary>' plan.md || fail "plan-md has no full plan"
PLAN_MD=plan-file.md j plan-md
cmp -s plan.md plan-file.md || fail "PLAN_MD output differs from stdout"
j apply
[ ! -f tfplan ] || fail "apply did not remove tfplan"
[ "$("$TF_BIN" output -raw message)" = "hello world" ] || fail "unexpected output"
j output
j ws-new smoke
j ws-select default
j ws | grep smoke >/dev/null || fail "workspace smoke missing"
j state | grep terraform_data.hello >/dev/null || fail "state is missing terraform_data.hello"
j state-show terraform_data.hello >/dev/null
j taint terraform_data.hello
j untaint terraform_data.hello
j taintm pet
j untaintm pet
j plan-destroy
j apply
[ -z "$("$TF_BIN" state list)" ] || fail "state not empty after destroy"

step "SOPS_DECRYPT=auto with no sops files changes nothing"
j plan 2>&1 | tee plan.log
if grep -q "SOPS" plan.log; then fail "SOPS messages without sops files"; fi
j apply
[ "$("$TF_BIN" output -raw api_token)" = "not-set" ] || fail "api_token should be the default"

if command -v sops >/dev/null 2>&1 && command -v age-keygen >/dev/null 2>&1; then
    step "SOPS encrypted tfvars"
    mkdir -p keys
    age-keygen -o keys/age.txt 2>/dev/null
    recipient=$(grep -o 'age1[0-9a-z]*' keys/age.txt | head -n1)
    printf 'creation_rules:\n  - age: %s\n' "$recipient" >.sops.yaml
    printf 'api_token = "s3cr3t-from-sops"\n' >secrets.sops.tfvars
    # The key path comes from .env, with ~ style expansion handled by the justfile
    printf 'SOPS_AGE_KEY_FILE=%s\n' "$work/keys/age.txt" >.env
    j sops-encrypt secrets.sops.tfvars
    grep -q 's3cr3t-from-sops' secrets.sops.tfvars && fail "secrets.sops.tfvars is not encrypted"
    if j sops-encrypt secrets.sops.tfvars 2>/dev/null; then fail "sops-encrypt accepted an encrypted file"; fi
    j sops-files | grep 'secrets.sops.tfvars: ok' >/dev/null || fail "sops-files did not report ok"
    j sops-check
    j plan 2>&1 | tee plan.log
    if grep -q 's3cr3t-from-sops' plan.log; then fail "secret leaked into the plan output"; fi
    grep -q 'holds the decrypted secrets' plan.log || fail "missing plan file warning"
    j plan-md >plan.md
    grep -q 'sensitive value' plan.md || fail "plan-md does not show the masked secret"
    if grep -q 's3cr3t-from-sops' plan.md; then fail "secret leaked into plan-md"; fi
    j apply
    [ "$("$TF_BIN" output -raw api_token)" = "s3cr3t-from-sops" ] || fail "api_token was not taken from secrets.sops.tfvars"
    j sops-decrypt secrets.sops.tfvars | grep 's3cr3t-from-sops' >/dev/null || fail "sops-decrypt failed"

    step "SOPS encrypted dotenv (.env.sops)"
    printf 'TF_VAR_greeting=from-sops-dotenv\n' >.env.sops
    j sops-encrypt .env.sops
    grep -q 'from-sops-dotenv' .env.sops && fail ".env.sops is not encrypted"
    j plan
    j apply
    [ "$("$TF_BIN" output -raw message)" = "from-sops-dotenv world" ] || fail "TF_VAR_greeting was not taken from .env.sops"
    rm .env.sops

    step "SOPS with a wrong key and SOPS_DECRYPT=true fails clearly"
    age-keygen -o keys/wrong.txt 2>/dev/null
    if SOPS_AGE_KEY_FILE="$work/keys/wrong.txt" SOPS_DECRYPT=true j plan >wrong.log 2>&1; then
        fail "plan succeeded with the wrong key"
    fi
    grep -q 'could not decrypt secrets.sops.tfvars' wrong.log || fail "no clear error for the wrong key"
    if SOPS_AGE_KEY_FILE="$work/keys/wrong.txt" j sops-check >/dev/null 2>&1; then fail "sops-check passed with the wrong key"; fi

    step "SOPS with a missing key and SOPS_DECRYPT=true fails clearly"
    if SOPS_AGE_KEY_FILE="$work/keys/missing.txt" SOPS_DECRYPT=true j plan >missing.log 2>&1; then
        fail "plan succeeded with a missing key"
    fi
    grep -q 'could not decrypt secrets.sops.tfvars' missing.log || fail "no clear error for the missing key"

    step "no decrypted files are left behind"
    if ls "${XDG_RUNTIME_DIR:-/nonexistent}"/xxjust-sops.* >/dev/null 2>&1; then fail "temp dir left in XDG_RUNTIME_DIR"; fi

    j plan-destroy
    j apply
elif [ "${REQUIRE_SOPS:-no}" = "yes" ]; then
    fail "sops and age-keygen are required (REQUIRE_SOPS=yes)"
else
    step "sops or age-keygen not installed, skipping the SOPS part"
fi

step "clean"
j clean
[ ! -d .terraform ] || fail ".terraform still there after clean"
printf '\nOK: terraform smoke test passed with %s\n' "$TF_BIN"
