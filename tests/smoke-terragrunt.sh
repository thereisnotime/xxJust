#!/usr/bin/env bash
# Smoke test for TF_BIN=terragrunt: single-unit recipes in tests/terragrunt/network and `run-all`
# across both units of the fixture. Runs in a throwaway copy.
#
#   TG_TF_PATH=tofu tests/smoke-terragrunt.sh
#
# Needs just, terragrunt and tofu or terraform (TG_TF_PATH picks one; terragrunt prefers tofu).
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
export TF_BIN=terragrunt NO_COLOR=1 TF_IN_AUTOMATION=1 TG_NO_COLOR=true TG_NON_INTERACTIVE=false
JUST=${JUST:-just}

work=$(mktemp -d "${TMPDIR:-/tmp}/xxjust-tg.XXXXXX")
trap 'rm -rf "$work"' EXIT
cp -r "$repo/tests/terragrunt/." "$work/"
cp "$repo/terraform/justfile" "$work/justfile"
cp "$repo/terraform/justfile" "$work/network/justfile"

step() { printf '\n==> %s\n' "$*"; }
fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}
j() { "$JUST" "$@"; }

step "single unit with $(terragrunt --version)"
cd "$work/network"
j req
j version
j init
j fmt-check
j validate
j plan
[ -f tfplan ] || fail "plan did not write tfplan"
# shellcheck disable=SC2016 # the backticks are Markdown
j plan-md | grep '^| create | `terraform_data.network` |$' >/dev/null || fail "plan-md did not list terraform_data.network"
j apply
[ ! -f tfplan ] || fail "apply did not remove tfplan"
j output | grep '10.0.0.0/16' >/dev/null || fail "unexpected output"
j state | grep terraform_data.network >/dev/null || fail "state is missing terraform_data.network"
j ws | grep default >/dev/null || fail "workspace list failed"
j unlock | grep 'No lock found' >/dev/null || fail "unlock found a lock that is not there"
j plan-destroy
j apply
[ -z "$(terragrunt run -- state list)" ] || fail "state not empty after destroy"

step "run-all across both units"
cd "$work"
j run-all validate
j run-all plan
if j run-all apply >refused.log 2>&1; then fail "run-all apply ran without CONFIRM=yes"; fi
grep -q 'CONFIRM=yes' refused.log || fail "no CONFIRM hint"
# Without TF_AUTO_APPROVE=true terragrunt must still ask, so with no input nothing gets applied
if CONFIRM=yes j run-all apply </dev/null >noinput.log 2>&1; then fail "run-all apply did not ask"; fi
[ -z "$(cd network && terragrunt run -- state list 2>/dev/null)" ] || fail "run-all apply auto-approved"
CONFIRM=yes TF_AUTO_APPROVE=true j run-all apply
(cd app && terragrunt run -- output -raw placement) | grep 'app in 10.0.0.0/16' >/dev/null || fail "app did not get the network output"
if j run-all destroy >refused.log 2>&1; then fail "run-all destroy ran without CONFIRM=yes"; fi
CONFIRM=yes TF_AUTO_APPROVE=true j run-all destroy
[ -z "$(cd app && terragrunt run -- state list)" ] || fail "app state not empty after run-all destroy"

step "run-all needs terragrunt"
if TF_BIN=tofu j run-all plan >wrong.log 2>&1; then fail "run-all ran without terragrunt"; fi
grep -q 'run-all needs terragrunt' wrong.log || fail "no clear error without terragrunt"

printf '\nOK: terragrunt smoke test passed\n'
