# Changelog

All notable changes to the justfiles. Versions follow the `JUST_VERSION` line in each file.

## 2.1.0 - 2026-12-02

### helm (new)

- `helm/justfile` for Helm 3 and 4 charts: deps, lint, template, kubeconform, diff, dry-run, install/rollback/uninstall, status, history, test, package and OCI push, helm-docs, SOPS-encrypted values files. Every cluster recipe needs an explicit `KUBE_CONTEXT` and never falls back to the current context. See [helm/README.md](helm/README.md).

### terraform

- `TF_BIN=terragrunt` works for single-unit recipes (`terragrunt run -- CMD` on 0.80+, plain passthrough on older releases), and the plan file stays next to `terragrunt.hcl`. `req` and `version` report terragrunt.
- New `run-all CMD...` runs a command across a terragrunt stack. `apply`/`destroy` need `CONFIRM=yes`, and units only auto-approve with `TF_AUTO_APPROVE=true`.
- New `plan-md`: the saved plan as Markdown (counts, address table, full text plan in `<details>`), to stdout or `PLAN_MD=file`. Built from `show -json`, so no values end up in the table; sensitive values stay masked.
- New `pre-commit` (fmt-check, validate, tflint, trivy) and `hook-install`.
- `trivy` keeps its cache in the `TRIVY_CACHE_VOLUME` volume (`xx-trivy-cache`); `cache-clean` removes it. `clean` also removes `.terragrunt-cache`.
- `unlock`'s lock ID detection no longer depends on the exact layout of the error, and it is now tested against a real stale lock.

### docker

- `RUN_ARGS` is passed to `run`, `build-run` and `shell` (ports, env, volumes).
- `REGISTRY_TLS_VERIFY=false` adds `--tls-verify=false` to podman `login`/`push`/`pull` for plain-http registries.
- `trivy` and `sbom` share the `TRIVY_CACHE_VOLUME` volume; `cache-clean` removes it. `sbom` writes through stdout, so it no longer needs `-u` with docker.
- New `pre-commit` (hadolint) and `hook-install`.

### All files

- `update-self` now downloads the asset from the latest GitHub release and verifies it against the release's `SHA256SUMS`; it stops without changes if `SHA256SUMS` is missing, has no entry for the file, or doesn't match. `UPDATE_CHANNEL=master` keeps the old raw-from-master behavior (no checksum, with a warning). `JUST_RELEASE_URL` sets where releases come from.
- `.pre-commit-hooks.yaml` with `xxjust-terraform`, `xxjust-docker` and `xxjust-helm` for the pre-commit framework.

### Repo

- Release workflow: on a `v*` tag it checks every `JUST_VERSION`, publishes `terraform.justfile`, `docker.justfile`, `helm.justfile` and `SHA256SUMS`, with notes from this file.
- CI: held-lock unlock test (http backend), terragrunt single unit and run-all, git hooks and the pre-commit framework, update-self against a fake release, registry push/pull, compose, multi-arch build, actionlint, shellcheck, and a parity check against xxMake (`tests/parity.sh`).
- Renovate keeps the tool images, the CI tool versions and the fixture images current, with tool image bumps grouped in one PR.

## 2.0.0 - 2026-12-02

Both justfiles were rewritten and now match the [xxMake](https://github.com/thereisnotime/xxMake) Makefiles recipe for recipe.

### terraform

- Works with Terraform and OpenTofu. `TF_BIN` defaults to `terraform` when installed, otherwise `tofu`.
- Safe plan/apply: `plan` writes `tfplan`, `apply` applies it and deletes it, or asks when there is no plan. New `tplan`, `plan-destroy`, `reconfigure`, `fmt-check`, `test`, `version`, `state-show`, `ws`, `ws-select`, `ws-new`, `output`, `show`, `lint` (tflint), `trivy`, `checkov`, `scan`, `lock`.
- SOPS support: encrypted `*.sops.tfvars` / `*.enc.tfvars` and `.env.sops` are decrypted on the fly into a private temp dir that is wiped afterwards. New `sops-files`, `sops-check`, `sops-edit`, `sops-encrypt`, `sops-decrypt`.
- **Breaking:** no more default `-auto-approve` (`TF_AUTO_APPLY` is gone, use `TF_AUTO_APPROVE=true` in CI). `all` stops after `plan`. `refresh` uses `apply -refresh-only`.
- **Breaking:** removed `blastradius`, `check-awscli-version` and `check-terraform-version`. `tfsec` now runs trivy.
- `unlock` takes an optional lock ID, `statebackup` writes to `state-backups/<workspace>_<timestamp>.tfstate`, `clean` keeps the lock file unless `CLEAN_LOCK=yes`.

### docker

- Podman first, docker as fallback (`CONTAINER_ENGINE`).
- `build` adds OCI labels and a git SHA tag. New `build-nc`, `build-multi`, `shell`, `exec`, `login`, `tag`, `sbom`, `history`, `size`, `scan`, `up`, `down`, `logs`, `ps`, `prune`, `version`, `req`.
- `lint` runs hadolint (MegaLinter moved to `megalint`), `test` uses `tests/test.yml` and the engine socket, `trivy`/`sbom`/`dive` scan a saved tar under podman.
- **Breaking:** `IMAGE_NAME` defaults to the directory name and `REGISTRY` to `docker.io`.

### Both

- Every variable can be set from the environment, `.env` or the command line.
- Recipes are grouped in `just --list`, and `just` alone shows the list.
- Dangerous recipes ask first unless `CONFIRM=yes`.
- Colors respect `NO_COLOR` and are off when stdout is not a terminal.
- Tool images are pinned in one place at the top of each file.
- `update-self` verifies the download, compares versions with `sort -V`, and updates the imported file when used through `import`.
- CI smoke tests both files with terraform, tofu and docker.

## 1.0

First release.
