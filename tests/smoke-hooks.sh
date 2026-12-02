#!/usr/bin/env bash
# pre-commit + hook-install in a throwaway git repo: the terraform fixture in infra/ and the docker
# fixture in image/. If the pre-commit framework is installed, also runs .pre-commit-hooks.yaml
# through `pre-commit try-repo`.
#
#   TF_BIN=terraform tests/smoke-hooks.sh
#
# Needs just, git, TF_BIN and a container engine (tflint, trivy and hadolint run in containers).
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
: "${TF_BIN:?set TF_BIN=terraform or TF_BIN=tofu}"
export TF_BIN NO_COLOR=1 TF_IN_AUTOMATION=1
JUST=${JUST:-just}

work=$(mktemp -d "${TMPDIR:-/tmp}/xxjust-hooks.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/infra" "$work/image"
cp -r "$repo/tests/terraform/." "$work/infra/"
cp "$repo/terraform/justfile" "$work/infra/justfile"
cp -r "$repo/tests/docker/." "$work/image/"
cp "$repo/docker/justfile" "$work/image/justfile"
cd "$work"
git init -q
git config user.name xxjust-test
git config user.email xxjust-test@example.invalid
printf '.terraform/\n.terraform.lock.hcl\n' >.gitignore
git add .gitignore
git commit -qm init

step() { printf '\n==> %s\n' "$*"; }
fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}
hook=.git/hooks/pre-commit

step "hook-install (terraform)"
"$JUST" --justfile infra/justfile hook-install
[ -x "$hook" ] || fail "hook not installed"
grep 'infra/justfile' "$hook" >/dev/null || fail "hook does not point at infra/justfile"
if "$JUST" --justfile infra/justfile hook-install 2>/dev/null; then fail "hook-install overwrote an existing hook"; fi
CONFIRM=yes "$JUST" --justfile infra/justfile hook-install

step "the hook runs pre-commit (fmt-check, validate, tflint, trivy)"
"$JUST" --justfile infra/justfile init
git add infra
git commit -qm "add infra" || fail "commit of a clean layer was rejected"
printf 'resource "terraform_data" "ugly" {\ninput="x"\n}\n' >infra/ugly.tf
git add infra/ugly.tf
if git commit -qm ugly >ugly.log 2>&1; then fail "badly formatted file got committed"; fi
git rm -qf --cached infra/ugly.tf
rm infra/ugly.tf

step "hook-install (docker) runs hadolint"
CONFIRM=yes "$JUST" --justfile image/justfile hook-install
git add image
git commit -qm "add image" || fail "commit of a clean Dockerfile was rejected"
echo 'RUN apk add curl' >>image/Dockerfile
git add image/Dockerfile
if git commit -qm "unpinned apk" >apk.log 2>&1; then fail "hadolint did not stop the commit"; fi
git checkout -q HEAD -- image/Dockerfile
rm -f "$hook"

if command -v pre-commit >/dev/null 2>&1; then
    step "pre-commit framework with .pre-commit-hooks.yaml (HEAD of this repo)"
    export PRE_COMMIT_HOME="$work/.pre-commit-cache"
    # the default args run `just pre-commit` in the repo root, so point the hooks at the subdirs
    cat >.pre-commit-config.yaml <<YAML
repos:
  - repo: $repo
    rev: $(git -C "$repo" rev-parse HEAD)
    hooks:
      - id: xxjust-terraform
        args: [--justfile, infra/justfile, pre-commit]
      - id: xxjust-docker
        args: [--justfile, image/justfile, pre-commit]
YAML
    pre-commit run --all-files || fail "pre-commit framework run failed"
else
    step "pre-commit framework not installed, skipping try-repo"
fi

printf '\nOK: hooks smoke test passed\n'
