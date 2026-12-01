# Changelog

All notable changes to the justfiles. Versions follow the `JUST_VERSION` line in each file.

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
