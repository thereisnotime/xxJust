# xxJust

[![CI](https://github.com/thereisnotime/xxJust/actions/workflows/ci.yml/badge.svg)](https://github.com/thereisnotime/xxJust/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Release](https://img.shields.io/github/v/release/thereisnotime/xxJust?label=release)](https://github.com/thereisnotime/xxJust/releases/latest)
[![Version](https://img.shields.io/badge/version-2.1.0-informational.svg)](CHANGELOG.md)
[![Renovate](https://img.shields.io/badge/renovate-enabled-brightgreen.svg?logo=renovatebot)](renovate.json)
[![Terraform | OpenTofu | Terragrunt](https://img.shields.io/badge/works%20with-Terraform%20%7C%20OpenTofu%20%7C%20Terragrunt-7B42BC.svg)](terraform/)
[![Helm 3 | 4](https://img.shields.io/badge/works%20with-Helm%203%20%7C%204-0F766E.svg)](helm/)
[![Podman | Docker](https://img.shields.io/badge/runs%20on-Podman%20%7C%20Docker-892CA0.svg)](docker/)
[![just](https://img.shields.io/badge/just-%E2%89%A5%201.43-orange.svg)](https://github.com/casey/just)

A biased collection of justfiles for Terraform/OpenTofu (and Terragrunt), Helm charts and container image projects. Drop one file next to your code, run `just`, and you get a grouped menu of recipes for the everyday work: planning and applying safely, poking at state, linting and scanning, releasing charts to a cluster without guessing the context, building and pushing images.

The same recipes, with the same names and variables, exist as GNU Make targets in the sibling repo [xxMake](https://github.com/thereisnotime/xxMake). The two are kept at parity, so pick whichever runner your team already has.

## Quick start

```bash
# Terraform / OpenTofu layer
curl -fsSL https://github.com/thereisnotime/xxJust/releases/latest/download/terraform.justfile -o justfile
just            # list recipes
just plan       # init, fmt, plan into ./tfplan
just apply      # apply exactly that plan

# Helm chart
curl -fsSL https://github.com/thereisnotime/xxJust/releases/latest/download/helm.justfile -o justfile
just lint template
just KUBE_CONTEXT=kind-dev install   # shows a diff, then asks

# Container image project
curl -fsSL https://github.com/thereisnotime/xxJust/releases/latest/download/docker.justfile -o justfile
just all        # hadolint, build, container-structure-test, trivy
```

To check a download by hand, fetch `SHA256SUMS` from the same release and run `sha256sum -c --ignore-missing SHA256SUMS` before renaming the file to `justfile`. Later, `just update-self` does that for you: it pulls the latest release of the file (or of the file you `import`), verifies the checksum and only replaces it when the release is newer.

## What's inside

```mermaid
flowchart LR
    J(["justfile"]) --> TF["terraform/justfile<br/>Terraform / OpenTofu / Terragrunt"]
    J --> HM["helm/justfile<br/>Helm 3 / 4"]
    J --> DK["docker/justfile<br/>Podman / Docker"]

    TF --> TCore["Core<br/>init, fmt, validate, test"]
    TF --> TPlan["Plan & Apply<br/>plan, apply, tplan, destroy, run-all"]
    TF --> TState["State<br/>state, import, taint, unlock"]
    TF --> TWs["Workspaces<br/>ws, ws-new, ws-select"]
    TF --> TInspect["Inspect<br/>output, show, graph, plan-md"]
    TF --> TQual["Quality & Security<br/>tflint, trivy, checkov, pre-commit"]
    TF --> TDocs["Docs & Visuals<br/>terraform-docs, rover, infracost"]
    TF --> TSops["Secrets (SOPS)<br/>encrypted tfvars and dotenv"]
    TF --> TMaint["Maintenance<br/>lock, clean, hook-install, update-self"]

    HM --> HCore["Core<br/>deps, lint, template"]
    HM --> HRel["Release<br/>diff, install, rollback, test"]
    HM --> HSops["Secrets (SOPS)<br/>encrypted values files"]
    HM --> HQual["Quality & Security<br/>kubeconform, trivy, checkov"]
    HM --> HPkg["Package<br/>package, push (OCI)"]
    HM --> HDocs["Docs<br/>helm-docs"]
    HM --> HMaint["Maintenance<br/>pre-commit, clean, update-self"]

    DK --> DBuild["Build<br/>build, build-multi, all"]
    DK --> DRun["Run<br/>run, shell, exec"]
    DK --> DReg["Registry<br/>login, tag, push, pull"]
    DK --> DQual["Quality & Security<br/>hadolint, trivy, sbom, pre-commit"]
    DK --> DCompose["Compose<br/>up, down, logs, ps"]
    DK --> DMaint["Maintenance<br/>clean, cache-clean, update-self"]

    classDef root fill:#1F2937,stroke:#111827,color:#fff
    classDef file fill:#334155,stroke:#1E293B,color:#fff
    classDef helm fill:#0F766E,stroke:#115E59,color:#fff
    classDef core fill:#4F46E5,stroke:#3730A3,color:#fff
    classDef plan fill:#059669,stroke:#047857,color:#fff
    classDef state fill:#D97706,stroke:#B45309,color:#fff
    classDef ws fill:#0891B2,stroke:#0E7490,color:#fff
    classDef inspect fill:#7C3AED,stroke:#6D28D9,color:#fff
    classDef quality fill:#DC2626,stroke:#B91C1C,color:#fff
    classDef docs fill:#DB2777,stroke:#BE185D,color:#fff
    classDef sops fill:#CA8A04,stroke:#A16207,color:#fff
    classDef maint fill:#475569,stroke:#334155,color:#fff
    classDef build fill:#4F46E5,stroke:#3730A3,color:#fff
    classDef run fill:#059669,stroke:#047857,color:#fff
    classDef registry fill:#0891B2,stroke:#0E7490,color:#fff
    classDef compose fill:#7C3AED,stroke:#6D28D9,color:#fff
    classDef release fill:#059669,stroke:#047857,color:#fff
    classDef package fill:#0F766E,stroke:#115E59,color:#fff

    class J root
    class TF,DK file
    class HM helm
    class TCore,HCore core
    class TPlan plan
    class HRel release
    class TState state
    class TWs ws
    class TInspect inspect
    class TQual,HQual,DQual quality
    class TDocs,HDocs docs
    class TSops,HSops sops
    class HPkg package
    class TMaint,HMaint,DMaint maint
    class DBuild build
    class DRun run
    class DReg registry
    class DCompose compose
```

| Folder | For | Docs |
| --- | --- | --- |
| [`terraform/`](terraform/) | Terraform and OpenTofu layers (and Terragrunt units): safe plan/apply, state and workspace helpers, plan as Markdown, linters and scanners, SOPS secrets | [terraform/README.md](terraform/README.md) |
| [`helm/`](helm/) | Helm 3/4 charts: lint, template, kubeconform, diff, install/rollback with an explicit `KUBE_CONTEXT`, SOPS values, OCI push | [helm/README.md](helm/README.md) |
| [`docker/`](docker/) | Container image projects: build with OCI labels, test, scan, SBOM, push, compose | [docker/README.md](docker/README.md) |

## Features

- **Terraform, OpenTofu and Terragrunt.** `TF_BIN` picks the binary (terraform if installed, otherwise tofu) and every recipe works with both. `TF_BIN=terragrunt` runs single units through terragrunt, and `run-all` covers a whole stack.
- **Helm without surprises.** Cluster recipes need an explicit `KUBE_CONTEXT`, print context/namespace/release before changing anything, show a diff and ask before installing.
- **Safe plan/apply.** `plan` writes a plan file, `apply` applies exactly that file and deletes it. Nothing auto-approves unless you set `TF_AUTO_APPROVE=true` for CI.
- **SOPS secrets.** Keep the key path in `.env` and encrypted tfvars or a `.env.sops` get decrypted on the fly into a private temp dir that is wiped afterwards.
- **Podman or Docker.** Third-party tools (tflint, trivy, checkov, hadolint, ...) run in containers through `CONTAINER_ENGINE`, which prefers podman when it is installed.
- **Configurable.** Every variable can be set from the environment, from a `.env` file or on the command line (`just TF_BIN=tofu plan`).
- **Guard rails.** Recipes that can lose state or data ask before they act; `CONFIRM=yes` skips the prompt in scripts.
- **Git hooks.** `just pre-commit` is a quick gate per folder, `just hook-install` wires it into git, and `.pre-commit-hooks.yaml` lets the pre-commit framework use it.
- **Verified self-update.** `just update-self` downloads the latest GitHub release, checks it against `SHA256SUMS` and replaces the file only when it is newer.

## Releases and update-self

Every release on GitHub carries `terraform.justfile`, `helm.justfile`, `docker.justfile` and a `SHA256SUMS` for them. The release workflow builds them from the tag, refuses to publish when a file's `JUST_VERSION` doesn't match the tag, and takes the notes from [CHANGELOG.md](CHANGELOG.md).

```mermaid
flowchart LR
    tag["git tag v2.1.0"] --> wf["release workflow"]
    wf --> vchk{"every JUST_VERSION<br/>== 2.1.0?"}
    vchk -- no --> fail["no release"]
    vchk -- yes --> rel["GitHub release<br/>*.justfile + SHA256SUMS<br/>notes from CHANGELOG"]
    rel --> upd["just update-self"]
    upd --> sum{"sha256 matches<br/>SHA256SUMS?"}
    sum -- no --> keep["stop, file untouched"]
    sum -- yes --> newer{"newer?<br/>sort -V"}
    newer -- yes --> write["replace the file"]
    newer -- no --> same["already up to date"]

    classDef maint fill:#475569,stroke:#334155,color:#fff
    classDef good fill:#059669,stroke:#047857,color:#fff
    classDef bad fill:#DC2626,stroke:#B91C1C,color:#fff

    class tag,wf,vchk,upd,sum,newer maint
    class rel,write,same good
    class fail,keep bad
```

`UPDATE_CHANNEL=master` gets the raw file from the master branch instead (no checksum, it warns). `JUST_RELEASE_URL` and `JUST_REPOSITORY` point the download somewhere else, for mirrors and tests.

## pre-commit

Each justfile has a `pre-commit` recipe that is quick enough to run on every commit:

| Folder | `just pre-commit` runs |
| --- | --- |
| `terraform/` | `fmt-check`, `validate`, `lint` (tflint), `trivy` |
| `helm/` | `lint`, `kubeconform` |
| `docker/` | `lint` (hadolint) |

`just hook-install` writes a `.git/hooks/pre-commit` that calls it. If you use the [pre-commit framework](https://pre-commit.com), this repo is a hook repository:

```yaml
repos:
  - repo: https://github.com/thereisnotime/xxJust
    rev: v2.1.0
    hooks:
      - id: xxjust-terraform
        args: [--justfile, infra/justfile, pre-commit]
      - id: xxjust-helm
        args: [--justfile, charts/app/justfile, pre-commit]
      - id: xxjust-docker
        args: [--justfile, images/api/justfile, pre-commit]
```

The hooks are `language: system`: they call your installed `just`, and the tools run in your container engine. Without `args` they run `just pre-commit` in the repo root.

## Philosophy

1. A justfile is self-contained: one file, no helper scripts to vendor.
2. `just` with no arguments shows a grouped menu with a description for every recipe.
3. Third-party tools run in containers, so the only things to install are just, git, curl and your container engine.
4. Being opinionated is fine when the opinion is a good practice (saved plans, no auto-approve, scanning before pushing).

## Requirements

- [just](https://github.com/casey/just) 1.43 or newer (tested with 1.59)
- bash 4+, git, curl, grep, sed, awk
- podman or docker for the containerized tools
- terraform >= 1.5 or tofu >= 1.6 for the terraform justfile (terragrunt optional)
- helm 3 or 4 for the helm justfile
- optional: sops and age for secrets, jq for `plan-md`, fzf for `taintfzf`, graphviz for `graph`

`just req` in either folder checks what you have.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Changes land in both xxJust and xxMake so the two stay in sync, and CI runs `tests/parity.sh` against xxMake to catch drift in recipe names, groups and variables. [Renovate](renovate.json) keeps the tool images and CI pins current. Release notes are in [CHANGELOG.md](CHANGELOG.md).

## License

[MIT](LICENSE)
