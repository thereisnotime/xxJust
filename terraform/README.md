# terraform

A justfile for Terraform and OpenTofu layers. It wraps the commands you run every day behind a safe plan/apply flow, adds state and workspace helpers, runs linters and scanners in containers, and decrypts SOPS secrets on the fly.

Same recipes as the [xxMake terraform Makefile](https://github.com/thereisnotime/xxMake/tree/master/terraform).

- [Install](#install)
- [Safe workflow](#safe-workflow)
- [Recipes](#recipes)
- [Variables](#variables)
- [Secrets with SOPS](#secrets-with-sops)
- [Update and import](#update-and-import)
- [Migrating from 1.x](#migrating-from-1x)

## Install

Put the file next to your `main.tf`:

```bash
curl -fsSL https://raw.githubusercontent.com/thereisnotime/xxJust/master/terraform/justfile -o justfile
just          # grouped list of recipes
just req      # check binaries and optional tools
```

It picks `terraform` when it is on your PATH and falls back to `tofu`. Force one with `TF_BIN`:

```bash
TF_BIN=tofu just plan        # from the environment
just TF_BIN=tofu plan        # on the command line
echo 'TF_BIN=tofu' >> .env   # or for the whole layer
```

## Safe workflow

`plan` always writes a plan file. `apply` applies exactly that file and then deletes it, so what you reviewed is what gets applied. Without a plan file, `apply` falls back to the binary's own interactive prompt. Nothing is ever auto-approved unless you set `TF_AUTO_APPROVE=true` (meant for CI).

```mermaid
flowchart LR
    init["just init"] --> fmt["just fmt"] --> validate["just validate"] --> plan["just plan"]
    plan --> file[("tfplan")]
    file --> review{"review the diff"}
    review -- "looks good" --> apply["just apply<br/>applies tfplan, then deletes it"]
    review -- "not yet" --> plan

    tplan["just tplan ADDR...<br/>targeted plan"] --> file
    pdestroy["just plan-destroy"] --> file
    refresh["just refresh<br/>apply -refresh-only"] --> ask{"binary asks<br/>yes / no"}
    tapply["just tapply ADDR...<br/>targeted apply"] --> ask
    destroy["just destroy"] --> ask

    classDef core fill:#4F46E5,stroke:#3730A3,color:#fff
    classDef plan fill:#059669,stroke:#047857,color:#fff
    classDef artifact fill:#334155,stroke:#1E293B,color:#fff
    classDef decision fill:#475569,stroke:#334155,color:#fff

    class init,fmt,validate core
    class plan,apply,tplan,pdestroy,refresh,tapply,destroy plan
    class file artifact
    class review,ask decision
```

`just all` runs init, fmt, validate and plan. It never applies.

## Recipes

```mermaid
flowchart TB
    subgraph Core
        direction LR
        c1["init"] ~~~ c2["upgrade"] ~~~ c3["migrate"] ~~~ c4["reconfigure"] ~~~ c5["validate"]
        c6["fmt"] ~~~ c7["fmt-check"] ~~~ c8["test"] ~~~ c9["version"] ~~~ c10["req"]
    end
    subgraph PA["Plan & Apply"]
        direction LR
        p1["plan"] ~~~ p2["apply"] ~~~ p3["tplan"] ~~~ p4["tapply"]
        p5["plan-destroy"] ~~~ p6["destroy"] ~~~ p7["refresh"] ~~~ p8["all"]
    end
    subgraph State
        direction LR
        s1["state"] ~~~ s2["state-show"] ~~~ s3["statepull"] ~~~ s4["statepush"] ~~~ s5["statebackup"] ~~~ s6["import"]
        s7["rmstate"] ~~~ s8["rmstateall"] ~~~ s9["mvstate"] ~~~ s10["unlock"]
        s11["taint"] ~~~ s12["untaint"] ~~~ s13["taintm"] ~~~ s14["untaintm"] ~~~ s15["taintfzf"] ~~~ s16["untaintfzf"]
    end
    subgraph Workspaces
        direction LR
        w1["ws"] ~~~ w2["ws-select"] ~~~ w3["ws-new"]
    end
    subgraph Inspect
        direction LR
        i1["output"] ~~~ i2["show"] ~~~ i3["providers"] ~~~ i4["info"] ~~~ i5["console"] ~~~ i6["graph"]
    end
    subgraph QS["Quality & Security"]
        direction LR
        q1["lint"] ~~~ q2["trivy"] ~~~ q3["tfsec"] ~~~ q4["checkov"]
        q5["kics"] ~~~ q6["semgrep"] ~~~ q7["megalint"] ~~~ q8["scan"]
    end
    subgraph DV["Docs & Visuals"]
        direction LR
        d1["docs"] ~~~ d2["rover"] ~~~ d3["cost / infracost"]
    end
    subgraph SOPS["Secrets (SOPS)"]
        direction LR
        x1["sops-files"] ~~~ x2["sops-check"] ~~~ x3["sops-edit"] ~~~ x4["sops-encrypt"] ~~~ x5["sops-decrypt"]
    end
    subgraph Maintenance
        direction LR
        m1["lock"] ~~~ m2["clean"] ~~~ m3["tfk8s"] ~~~ m4["update-self"] ~~~ m5["help"]
    end

    Core ~~~ PA ~~~ State ~~~ Workspaces ~~~ Inspect ~~~ QS ~~~ DV ~~~ SOPS ~~~ Maintenance

    classDef core fill:#4F46E5,stroke:#3730A3,color:#fff
    classDef plan fill:#059669,stroke:#047857,color:#fff
    classDef state fill:#D97706,stroke:#B45309,color:#fff
    classDef ws fill:#0891B2,stroke:#0E7490,color:#fff
    classDef inspect fill:#7C3AED,stroke:#6D28D9,color:#fff
    classDef quality fill:#DC2626,stroke:#B91C1C,color:#fff
    classDef docs fill:#DB2777,stroke:#BE185D,color:#fff
    classDef sops fill:#CA8A04,stroke:#A16207,color:#fff
    classDef maint fill:#475569,stroke:#334155,color:#fff

    class c1,c2,c3,c4,c5,c6,c7,c8,c9,c10 core
    class p1,p2,p3,p4,p5,p6,p7,p8 plan
    class s1,s2,s3,s4,s5,s6,s7,s8,s9,s10,s11,s12,s13,s14,s15,s16 state
    class w1,w2,w3 ws
    class i1,i2,i3,i4,i5,i6 inspect
    class q1,q2,q3,q4,q5,q6,q7,q8 quality
    class d1,d2,d3 docs
    class x1,x2,x3,x4,x5 sops
    class m1,m2,m3,m4,m5 maint
```

Recipes marked ⚠️ ask for confirmation first; set `CONFIRM=yes` to skip the prompt (for scripts and CI).

### Core

| Recipe | What it does | Example |
| --- | --- | --- |
| `init` | `init` | `just init` |
| `upgrade` | `init -upgrade` (providers and modules) | `just upgrade` |
| `migrate` | `init -migrate-state` after a backend change | `just migrate` |
| `reconfigure` | `init -reconfigure`, ignoring the saved backend config | `just reconfigure` |
| `validate` | validate the configuration | `just validate` |
| `fmt` | `fmt -recursive` (skips SOPS-encrypted tfvars) | `just fmt` |
| `fmt-check` | `fmt -check -recursive -diff`, for CI | `just fmt-check` |
| `test` | native test framework (`*.tftest.hcl`) | `just test` |
| `version` | justfile and binary versions | `just version` |
| `req` | checks the binary (terraform >= 1.5, tofu >= 1.6), the container engine and optional tools | `just req` |

### Plan & Apply

| Recipe | What it does | Example |
| --- | --- | --- |
| `plan` | init + fmt, then plan into `TF_PLAN_FILE` | `just plan` |
| `apply` | apply `TF_PLAN_FILE` and delete it; without one, interactive apply | `just apply` |
| `tplan ADDR...` | targeted plan into the plan file | `just tplan module.vpc aws_eip.nat` |
| `tapply ADDR...` | interactive targeted apply | `just tapply 'aws_instance.web["a"]'` |
| `plan-destroy` | destroy plan into the plan file, then `just apply` | `just plan-destroy` |
| `destroy` | interactive destroy | `just destroy` |
| `refresh` | `apply -refresh-only` (interactive) | `just refresh` |
| `all` | init, fmt, validate, plan. Never applies | `just all` |

`-target` also pulls in everything the targets depend on, so a targeted plan can touch more than you listed. Both recipes print a reminder.

### State

| Recipe | What it does | Example |
| --- | --- | --- |
| `state` | `state list` | `just state` |
| `state-show ADDR` | `state show` | `just state-show aws_s3_bucket.logs` |
| `statepull` | print the state, even if it is remote | `just statepull > state.json` |
| `statepush FILE` ⚠️ | overwrite the state with a local file | `just statepush state.json` |
| `statebackup` | save the state to `state-backups/<workspace>_<timestamp>.tfstate` | `just statebackup` |
| `import ADDR ID` | import existing infrastructure | `just import aws_s3_bucket.logs my-logs` |
| `rmstate ADDR...` ⚠️ | forget resources (they stay in the cloud) | `just rmstate aws_s3_bucket.old` |
| `rmstateall` ⚠️ | forget everything | `CONFIRM=yes just rmstateall` |
| `mvstate SRC DST` ⚠️ | move/rename an address | `just mvstate aws_instance.a aws_instance.b` |
| `taint ADDR...` | mark for replacement | `just taint aws_instance.web` |
| `untaint ADDR...` | remove the taint | `just untaint aws_instance.web` |
| `taintm MODULE` | taint every resource of a module | `just taintm vpc` |
| `untaintm MODULE` | untaint every resource of a module | `just untaintm vpc` |
| `taintfzf` | pick resources to taint with fzf (TAB = multi) | `just taintfzf` |
| `untaintfzf` | pick resources to untaint with fzf | `just untaintfzf` |
| `unlock [LOCK_ID]` ⚠️ | force-unlock; finds the lock ID itself when you leave it out | `just unlock` |

### Workspaces

| Recipe | What it does | Example |
| --- | --- | --- |
| `ws` | list workspaces | `just ws` |
| `ws-select NAME` | switch workspace | `just ws-select prod` |
| `ws-new NAME` | create and switch | `just ws-new staging` |

### Inspect

| Recipe | What it does | Example |
| --- | --- | --- |
| `output` | outputs | `just output` |
| `show` | the saved plan if there is one, otherwise the state | `just show` |
| `providers` | providers and the modules that need them | `just providers` |
| `info` | providers, workspaces, state, version and outputs in one go | `just info` |
| `console` | interactive console (with SOPS vars loaded) | `just console` |
| `graph` | dependency graph to `graph.svg` (needs graphviz) | `just graph` |

### Quality & Security

All of these run in containers through `CONTAINER_ENGINE`.

| Recipe | What it does | Example |
| --- | --- | --- |
| `lint` | tflint `--init`, then `--recursive` | `just lint` |
| `trivy` | `trivy config` misconfiguration scan | `just trivy` |
| `tfsec` | deprecated, tfsec moved into trivy; runs `trivy` | `just tfsec` |
| `checkov` | checkov scan | `just checkov` |
| `kics` | KICS scan | `just kics` |
| `semgrep` | semgrep `--config auto` | `just semgrep` |
| `megalint` | MegaLinter terraform flavor on the whole git repo (slow) | `just megalint` |
| `scan` | `lint` + `trivy` | `just scan` |

### Docs & Visuals

| Recipe | What it does | Example |
| --- | --- | --- |
| `docs` | injects a terraform-docs table into `README.md` (between `<!-- BEGIN_TF_DOCS -->` and `<!-- END_TF_DOCS -->`) | `just docs` |
| `rover` | plans, converts to `plan.json` and serves Rover on http://localhost:9000 | `just rover` |
| `cost` / `infracost` | infracost breakdown | `just cost` |

infracost needs an API key: either `~/.config/infracost/credentials.yml` (created by `infracost auth login`) or `INFRACOST_API_KEY` in your environment or `.env`.

### Secrets (SOPS)

| Recipe | What it does | Example |
| --- | --- | --- |
| `sops-files` | lists detected encrypted files and whether the current key opens them (never prints contents) | `just sops-files` |
| `sops-check` | fails if sops is missing or any detected file cannot be decrypted | `just sops-check` |
| `sops-edit FILE` | `sops edit` | `just sops-edit secrets.sops.tfvars` |
| `sops-encrypt FILE` | encrypt in place with your `.sops.yaml` rules; refuses already-encrypted files | `just sops-encrypt secrets.sops.tfvars` |
| `sops-decrypt FILE` ⚠️ | print the decrypted file to stdout, never to disk | `just sops-decrypt .env.sops` |

### Maintenance

| Recipe | What it does | Example |
| --- | --- | --- |
| `lock` | `providers lock` for every platform in `TF_LOCK_PLATFORMS` | `just lock` |
| `clean` ⚠️ | removes `.terraform`, the plan file, `plan.json`, `graph.svg`, `.infracost`; the lock file only with `CLEAN_LOCK=yes` | `just clean` |
| `tfk8s` | converts `input.yaml` to `converted.tf` with [tfk8s](https://github.com/jrhouston/tfk8s) | `just tfk8s` |
| `update-self` | updates this justfile, or the imported one | `just update-self` |
| `help` | same as `just` | `just help` |

## Variables

Set them in the environment, in `.env`, or on the command line (`just NAME=value recipe`). The command line wins, then the environment, then `.env`.

| Variable | Default | Meaning |
| --- | --- | --- |
| `TF_BIN` | `terraform` if on PATH, else `tofu` | binary to run |
| `TF_PLAN_FILE` | `tfplan` | plan file written by `plan` and used by `apply` |
| `TF_PARALLELISM` | `20` | `-parallelism` for plan/apply/destroy |
| `TF_MORE_ARGS` | `-compact-warnings` | extra flags for plan, apply, destroy and refresh |
| `TF_AUTO_APPROVE` | `false` | `true` adds `-auto-approve` to apply, tapply and destroy. CI only |
| `TF_LOCK_PLATFORMS` | `linux_amd64 linux_arm64 darwin_amd64 darwin_arm64 windows_amd64` | platforms for `lock` |
| `CONFIRM` | `no` | `yes` skips confirmation prompts |
| `CLEAN_LOCK` | `no` | `yes` makes `clean` remove `.terraform.lock.hcl` too |
| `CONTAINER_ENGINE` | `podman` if on PATH, else `docker` | engine for the tool containers |
| `SOPS_DECRYPT` | `auto` | `auto`, `true` (required) or `false` (off) |
| `SOPS_VAR_FILES` | auto-detected | space-separated encrypted tfvars to pass as `-var-file` |
| `SOPS_DOTENV` | `.env.sops` | encrypted dotenv to export into the binary's environment |
| `NO_COLOR` | unset | set to anything to turn colors off (they are also off when stdout is not a terminal) |
| `TFLINT_IMAGE` | `ghcr.io/terraform-linters/tflint:v0.66.0` | tool image |
| `TRIVY_IMAGE` | `docker.io/aquasec/trivy:0.77.0` | tool image |
| `CHECKOV_IMAGE` | `docker.io/bridgecrew/checkov:3` | tool image |
| `KICS_IMAGE` | `docker.io/checkmarx/kics:v2.2.1` | tool image |
| `SEMGREP_IMAGE` | `docker.io/semgrep/semgrep:1.187.0` | tool image |
| `MEGALINTER_IMAGE` | `ghcr.io/oxsecurity/megalinter-terraform:v10` | tool image |
| `TFDOCS_IMAGE` | `quay.io/terraform-docs/terraform-docs:0.25.1` | tool image |
| `ROVER_IMAGE` | `docker.io/im2nguyen/rover:v0.3.3` | tool image |
| `INFRACOST_IMAGE` | `docker.io/infracost/infracost:0.10` | tool image |

Example `.env`:

```bash
TF_BIN=tofu
TF_PARALLELISM=10
SOPS_AGE_KEY_FILE=~/.config/sops/age/prod.txt
```

With rootless podman nothing else is needed. The tool containers get the project mounted with `--security-opt label=disable`, which works with and without SELinux.

## Secrets with SOPS

[SOPS](https://getsops.io) keys go in `.env` (or your environment), and the justfile hands them to everything it runs. Anything sops understands works: `SOPS_AGE_KEY_FILE`, `SOPS_AGE_KEY`, `SOPS_AGE_SSH_PRIVATE_KEY_FILE`, `SOPS_KMS_ARN`, `SOPS_PGP_FP`, `GNUPGHOME`, plus the usual AWS/GCP/Azure credentials for KMS. Use an absolute path or `~/...` for key files; a leading `~` is expanded for you.

```bash
# .env
SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt
```

There are three ways to use it, and you can mix them:

1. **The sops provider.** With [carlpett/sops](https://registry.terraform.io/providers/carlpett/sops/latest) and a `data "sops_file"` block, the provider decrypts at plan time by itself. Exporting the key is all that is needed.
2. **Encrypted tfvars.** Files named `*.sops.tfvars`, `*.enc.tfvars`, `*.sops.tfvars.json` or `*.enc.tfvars.json` that carry sops metadata are found automatically (or list them in `SOPS_VAR_FILES`). Before plan, tplan, plan-destroy, apply without a saved plan, tapply, destroy, refresh, console, import and test, each one is decrypted into a private temp dir (`$XDG_RUNTIME_DIR` when available, mode 700) and passed as `-var-file`. The dir is removed when the recipe exits, also on errors and Ctrl+C. A saved plan already contains the values, so `apply` of a plan file never gets `-var-file`.
3. **Encrypted dotenv.** If `.env.sops` (`SOPS_DOTENV`) exists, its variables are exported to the binary, so `TF_VAR_*` values and provider credentials can live there. They are kept in memory, never written to disk.

`SOPS_DECRYPT=auto` (default) decrypts when it finds encrypted files and warns if it can't. `true` makes it required: a missing sops binary, a wrong key or an undecryptable file stops the recipe. `false` turns all of it off.

```mermaid
sequenceDiagram
    autonumber
    participant Env as .env
    participant Just as just plan
    participant Sops as sops
    participant Tmp as private temp dir
    participant TF as terraform / tofu
    Env->>Just: SOPS_AGE_KEY_FILE=~/...
    Just->>Just: expand ~ and export the key
    Just->>Sops: decrypt secrets.sops.tfvars
    Sops->>Tmp: 1-secrets.tfvars (mode 600)
    Just->>Sops: decrypt .env.sops (in memory)
    Just->>TF: plan -out=tfplan -var-file=tmp/1-secrets.tfvars
    TF-->>Just: plan saved
    Just->>Tmp: rm -rf on exit, error or Ctrl+C
    Just-->>Just: warn: tfplan holds the secrets in plain text
```

Getting started with age:

```bash
age-keygen -o ~/.config/sops/age/keys.txt
cat > .sops.yaml <<'EOF'
creation_rules:
  - age: age1...your-public-key...
EOF
echo 'db_password = "hunter2"' > secrets.sops.tfvars
just sops-encrypt secrets.sops.tfvars
just sops-check
just plan
```

The plan file holds the decrypted values in plain text, and so does `plan.json` from `rover`. `apply` deletes the plan file after use and `clean` removes both. Suggested `.gitignore`:

```gitignore
.terraform/
tfplan
*.tfplan
plan.json
graph.svg
.infracost/
state-backups/
*.dec.*
.env
```

Two practical notes: encrypted `*.sops.tfvars` are no longer valid HCL, so `fmt` and `fmt-check` skip them; and never run these recipes with `set -x` or `just --verbose` while secrets are in play.

## Update and import

`just update-self` downloads the latest release, checks that it is not empty and has a `JUST_VERSION` line, compares versions with `sort -V`, and replaces the file only when the download is newer. GitHub caches raw files for about 5 minutes.

In a repo with many layers you can keep one copy and import it from small stubs. `update-self` then updates the imported file, not the stub:

```just
# live/prod/justfile
import '../../justfiles/terraform.just'
```

```mermaid
flowchart LR
    stub["live/prod/justfile<br/>import '../../justfiles/terraform.just'"] --> shared["justfiles/terraform.just<br/>JUST_VERSION := 2.0.0"]
    upd["just update-self"] --> dl["download to a temp file"]
    dl --> chk{"non-empty and<br/>has JUST_VERSION?"}
    chk -- no --> stop["stop, nothing changed"]
    chk -- yes --> cmp{"newer?<br/>sort -V"}
    cmp -- no --> keep["already up to date"]
    cmp -- yes --> write["overwrite the file that<br/>defines update-self"]
    write --> shared

    classDef maint fill:#475569,stroke:#334155,color:#fff
    classDef file fill:#334155,stroke:#1E293B,color:#fff
    classDef bad fill:#DC2626,stroke:#B91C1C,color:#fff
    classDef good fill:#059669,stroke:#047857,color:#fff

    class upd,dl,chk,cmp maint
    class stub,shared file
    class stop bad
    class keep,write good
```

## Migrating from 1.x

- **No more auto-approve.** 1.x applied with `-auto-approve` by default (`TF_AUTO_APPLY`). That variable is gone; `apply` applies the saved plan or asks. Use `TF_AUTO_APPROVE=true` in CI if you really need it.
- **`all` no longer applies.** It is now init, fmt, validate and plan.
- **`plan` writes `tfplan`.** Add it to `.gitignore`.
- **`refresh`** uses `apply -refresh-only` since the `refresh` command is deprecated, and it asks before writing.
- **tfsec → trivy.** tfsec was merged into trivy; `tfsec` still works but runs `trivy`.
- **Removed:** `blastradius` (the project is dead), `check-awscli-version` and `check-terraform-version` (`req` covers the binary; not every project is on AWS).
- **Renamed arguments:** recipes take positional arguments, e.g. `just taint ADDR`, `just mvstate SRC DST`, `just ws-select NAME`.
- **Containers:** tools run with podman when installed, otherwise docker. Set `CONTAINER_ENGINE=docker` to force docker.
- **`statebackup`** writes to `state-backups/` and names the file after the current workspace.
- **Old clients update fine:** a 1.x `update-self` reads `JUST_VERSION := "2.0.0"` correctly and upgrades.
