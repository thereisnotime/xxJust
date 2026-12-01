# xxJust

[![CI](https://github.com/thereisnotime/xxJust/actions/workflows/ci.yml/badge.svg)](https://github.com/thereisnotime/xxJust/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Version](https://img.shields.io/badge/version-2.0.0-informational.svg)](CHANGELOG.md)
[![Terraform | OpenTofu](https://img.shields.io/badge/works%20with-Terraform%20%7C%20OpenTofu-7B42BC.svg)](terraform/)
[![Podman | Docker](https://img.shields.io/badge/runs%20on-Podman%20%7C%20Docker-892CA0.svg)](docker/)
[![just](https://img.shields.io/badge/just-%E2%89%A5%201.43-orange.svg)](https://github.com/casey/just)

A biased collection of justfiles for Terraform/OpenTofu and container image projects. Drop one file next to your code, run `just`, and you get a grouped menu of recipes for the everyday work: planning and applying safely, poking at state, linting and scanning, building and pushing images.

The same recipes, with the same names and variables, exist as GNU Make targets in the sibling repo [xxMake](https://github.com/thereisnotime/xxMake). The two are kept at parity, so pick whichever runner your team already has.

## Quick start

```bash
# Terraform / OpenTofu layer
curl -fsSL https://raw.githubusercontent.com/thereisnotime/xxJust/master/terraform/justfile -o justfile
just            # list recipes
just plan       # init, fmt, plan into ./tfplan
just apply      # apply exactly that plan

# Container image project
curl -fsSL https://raw.githubusercontent.com/thereisnotime/xxJust/master/docker/justfile -o justfile
just all        # hadolint, build, container-structure-test, trivy
```

Later, `just update-self` pulls the latest release of the file (or of the file you `import`).

## What's inside

```mermaid
flowchart LR
    J(["justfile"]) --> TF["terraform/justfile<br/>Terraform / OpenTofu"]
    J --> DK["docker/justfile<br/>Podman / Docker"]

    TF --> TCore["Core<br/>init, fmt, validate, test"]
    TF --> TPlan["Plan & Apply<br/>plan, apply, tplan, destroy"]
    TF --> TState["State<br/>state, import, taint, unlock"]
    TF --> TWs["Workspaces<br/>ws, ws-new, ws-select"]
    TF --> TInspect["Inspect<br/>output, show, graph, console"]
    TF --> TQual["Quality & Security<br/>tflint, trivy, checkov, kics"]
    TF --> TDocs["Docs & Visuals<br/>terraform-docs, rover, infracost"]
    TF --> TSops["Secrets (SOPS)<br/>encrypted tfvars and dotenv"]
    TF --> TMaint["Maintenance<br/>lock, clean, update-self"]

    DK --> DBuild["Build<br/>build, build-multi, all"]
    DK --> DRun["Run<br/>run, shell, exec"]
    DK --> DReg["Registry<br/>login, tag, push, pull"]
    DK --> DQual["Quality & Security<br/>hadolint, trivy, sbom, dive"]
    DK --> DCompose["Compose<br/>up, down, logs, ps"]
    DK --> DMaint["Maintenance<br/>clean, prune, update-self"]

    classDef root fill:#1F2937,stroke:#111827,color:#fff
    classDef file fill:#334155,stroke:#1E293B,color:#fff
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

    class J root
    class TF,DK file
    class TCore core
    class TPlan plan
    class TState state
    class TWs ws
    class TInspect inspect
    class TQual,DQual quality
    class TDocs docs
    class TSops sops
    class TMaint,DMaint maint
    class DBuild build
    class DRun run
    class DReg registry
    class DCompose compose
```

| Folder | For | Docs |
| --- | --- | --- |
| [`terraform/`](terraform/) | Terraform and OpenTofu layers: safe plan/apply, state and workspace helpers, linters and scanners, SOPS secrets | [terraform/README.md](terraform/README.md) |
| [`docker/`](docker/) | Container image projects: build with OCI labels, test, scan, SBOM, push, compose | [docker/README.md](docker/README.md) |

## Features

- **Terraform and OpenTofu.** `TF_BIN` picks the binary (terraform if installed, otherwise tofu) and every recipe works with both.
- **Safe plan/apply.** `plan` writes a plan file, `apply` applies exactly that file and deletes it. Nothing auto-approves unless you set `TF_AUTO_APPROVE=true` for CI.
- **SOPS secrets.** Keep the key path in `.env` and encrypted tfvars or a `.env.sops` get decrypted on the fly into a private temp dir that is wiped afterwards.
- **Podman or Docker.** Third-party tools (tflint, trivy, checkov, hadolint, ...) run in containers through `CONTAINER_ENGINE`, which prefers podman when it is installed.
- **Configurable.** Every variable can be set from the environment, from a `.env` file or on the command line (`just TF_BIN=tofu plan`).
- **Guard rails.** Recipes that can lose state or data ask before they act; `CONFIRM=yes` skips the prompt in scripts.
- **Self-updating.** `just update-self` downloads the latest release, checks it and replaces the file only when it is newer.

## Philosophy

1. A justfile is self-contained: one file, no helper scripts to vendor.
2. `just` with no arguments shows a grouped menu with a description for every recipe.
3. Third-party tools run in containers, so the only things to install are just, git, curl and your container engine.
4. Being opinionated is fine when the opinion is a good practice (saved plans, no auto-approve, scanning before pushing).

## Requirements

- [just](https://github.com/casey/just) 1.43 or newer (tested with 1.59)
- bash 4+, git, curl, grep, sed, awk
- podman or docker for the containerized tools
- terraform >= 1.5 or tofu >= 1.6 for the terraform justfile
- optional: sops and age for secrets, fzf for `taintfzf`, graphviz for `graph`

`just req` in either folder checks what you have.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Changes land in both xxJust and xxMake so the two stay in sync. Release notes are in [CHANGELOG.md](CHANGELOG.md).

## License

[MIT](LICENSE)
