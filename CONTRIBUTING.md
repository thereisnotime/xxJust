# Contributing

Thanks for helping out. xxJust and [xxMake](https://github.com/thereisnotime/xxMake) ship the same recipes under the same names, so most changes touch both repos.

## Adding or changing a recipe

1. Add it to the justfile here **and** to the Makefile in xxMake, with the same name, variables and behavior.
2. Give it a doc comment and a `[group('...')]` attribute (in xxMake: a `## description` on the target line under the right `##@ Section`). Use one of the existing groups.
3. Use `TF_BIN` / `CONTAINER_ENGINE` instead of hardcoding binaries. Third-party tools run in containers; add the image as a `*_IMAGE` variable at the top, pinned to a real tag.
4. Anything that can lose state or data must ask first and respect `CONFIRM=yes`.
5. Update the recipe table (and the diagrams, if the group changes) in the folder's README.
6. Add a line to [CHANGELOG.md](CHANGELOG.md). Versions are bumped for all files at release time (see below).

## Checks

```bash
for f in terraform/justfile docker/justfile helm/justfile; do just --justfile "$f" --fmt --check --unstable; done
shellcheck tests/*.sh
TF_BIN=terraform REQUIRE_SOPS=yes tests/smoke-terraform.sh   # and TF_BIN=tofu
TF_BIN=terraform tests/smoke-unlock.sh                        # stale lock on the http backend
TG_TF_PATH=tofu tests/smoke-terragrunt.sh                     # needs terragrunt on PATH
TF_BIN=terraform tests/smoke-hooks.sh                         # hook-install and pre-commit
tests/smoke-update-self.sh                                    # update-self against a fake release
tests/parity.sh ../xxMake .                                   # same recipes, groups and variables as xxMake
```

CI runs all of these plus the docker job (registry push/pull, compose, multi-arch build) and the helm job on kind. Use podman for local container runs.

## Parity with xxMake

`tests/parity.sh XXMAKE_DIR XXJUST_DIR` is the same script in both repos. For terraform, docker and helm it compares the Makefile targets (`target: ## ...` lines and their `##@ Section`) with the justfile's public recipes and aliases (and their `[group]`), and the public variables (`NAME ?=` / `ifeq ($(origin NAME),undefined)` against `NAME := env("NAME", ...)`, with `MAKE_`/`JUST_` treated as the same prefix). A component missing on one side is skipped with a warning; any other difference fails the `parity` CI job. If you change the script, change it in xxMake too.

## Releasing

1. Bump `JUST_VERSION` in **every** justfile (terraform, docker, helm) to the new version, even the ones that didn't change. Keep the line format `JUST_VERSION := "X.Y.Z"`: older clients parse it.
2. Add a `## X.Y.Z - YYYY-MM-DD` section to [CHANGELOG.md](CHANGELOG.md). The release notes are taken from it.
3. Merge to master, then tag and push: `git tag vX.Y.Z && git push origin vX.Y.Z`.
4. The release workflow refuses to publish if any `JUST_VERSION` differs from the tag. Otherwise it uploads `terraform.justfile`, `docker.justfile`, `helm.justfile` and `SHA256SUMS`, which is what `update-self` downloads.
5. Release xxMake with the same version.

## Commits and pull requests

- Short commit messages in the style of the history: `feat: ...`, `fix: ...`, `docs: ...`, `ci: ...`.
- One topic per pull request, and link the matching xxMake pull request.

By contributing you agree that your work is released under the [MIT License](LICENSE).
