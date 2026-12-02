# terraform

A justfile for Terraform and OpenTofu layers, and for Terragrunt units. It wraps the commands you run every day behind a safe plan/apply flow, adds state and workspace helpers, runs linters and scanners in containers, decrypts SOPS secrets on the fly, and can gate your commits with a git hook.

Same recipes as the [xxMake terraform Makefile](https://github.com/thereisnotime/xxMake/tree/master/terraform).

- [Install](#install)
- [Safe workflow](#safe-workflow)
- [Recipes](#recipes)
- [Variables](#variables)
- [Secrets with SOPS](#secrets-with-sops)
- [Terragrunt](#terragrunt)
- [Plan as Markdown](#plan-as-markdown)
- [Git hooks and pre-commit](#git-hooks-and-pre-commit)
- [Unlocking a stuck state](#unlocking-a-stuck-state)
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
    file --> md["just plan-md<br/>Markdown for the PR"]
    md --> review

    tplan["just tplan ADDR...<br/>targeted plan"] --> file
    pdestroy["just plan-destroy"] --> file
    refresh["just refresh<br/>apply -refresh-only"] --> ask{"binary asks<br/>yes / no"}
    tapply["just tapply ADDR...<br/>targeted apply"] --> ask
    destroy["just destroy"] --> ask

    classDef core fill:#4F46E5,stroke:#3730A3,color:#fff
    classDef plan fill:#059669,stroke:#047857,color:#fff
    classDef inspect fill:#7C3AED,stroke:#6D28D9,color:#fff
    classDef artifact fill:#334155,stroke:#1E293B,color:#fff
    classDef decision fill:#475569,stroke:#334155,color:#fff

    class init,fmt,validate core
    class plan,apply,tplan,pdestroy,refresh,tapply,destroy plan
    class md inspect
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
        p5["plan-destroy"] ~~~ p6["destroy"] ~~~ p7["refresh"] ~~~ p8["all"] ~~~ p9["run-all"]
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
        i1["output"] ~~~ i2["show"] ~~~ i3["providers"] ~~~ i4["info"] ~~~ i5["console"] ~~~ i6["graph"] ~~~ i7["plan-md"]
    end
    subgraph QS["Quality & Security"]
        direction LR
        q1["lint"] ~~~ q2["trivy"] ~~~ q3["tfsec"] ~~~ q4["checkov"]
        q5["kics"] ~~~ q6["semgrep"] ~~~ q7["megalint"] ~~~ q8["scan"] ~~~ q9["pre-commit"]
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
        m1["lock"] ~~~ m2["clean"] ~~~ m3["cache-clean"] ~~~ m4["tfk8s"]
        m5["hook-install"] ~~~ m6["update-self"] ~~~ m7["help"]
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
    class p1,p2,p3,p4,p5,p6,p7,p8,p9 plan
    class s1,s2,s3,s4,s5,s6,s7,s8,s9,s10,s11,s12,s13,s14,s15,s16 state
    class w1,w2,w3 ws
    class i1,i2,i3,i4,i5,i6,i7 inspect
    class q1,q2,q3,q4,q5,q6,q7,q8,q9 quality
    class d1,d2,d3 docs
    class x1,x2,x3,x4,x5 sops
    class m1,m2,m3,m4,m5,m6,m7 maint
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
| `version` | justfile and binary versions (and terragrunt's) | `just version` |
| `req` | checks the binary (terraform >= 1.5, tofu >= 1.6; with terragrunt also the binary it wraps), the container engine and optional tools (jq, terragrunt, sops, ...) | `just req` |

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
| `run-all CMD...` | terragrunt only: runs CMD in every unit below the current dir (`terragrunt run --all`); `apply`/`destroy` need `CONFIRM=yes` | `just TF_BIN=terragrunt run-all plan` |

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
| `unlock [LOCK_ID]` ⚠️ | force-unlock; finds the lock ID itself when you leave it out ([details](#unlocking-a-stuck-state)) | `just unlock` |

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
| `plan-md` | the saved plan as Markdown: counts, an address table and the full text plan in `<details>`; stdout or `PLAN_MD=file` (needs jq) | `just PLAN_MD=plan.md plan-md` |

### Quality & Security

All of these run in containers through `CONTAINER_ENGINE`.

| Recipe | What it does | Example |
| --- | --- | --- |
| `lint` | tflint `--init`, then `--recursive` | `just lint` |
| `trivy` | `trivy config` misconfiguration scan (checks cached in `TRIVY_CACHE_VOLUME`) | `just trivy` |
| `tfsec` | deprecated, tfsec moved into trivy; runs `trivy` | `just tfsec` |
| `checkov` | checkov scan | `just checkov` |
| `kics` | KICS scan | `just kics` |
| `semgrep` | semgrep `--config auto` | `just semgrep` |
| `megalint` | MegaLinter terraform flavor on the whole git repo (slow) | `just megalint` |
| `scan` | `lint` + `trivy` | `just scan` |
| `pre-commit` | fast gate for git hooks: `fmt-check`, `validate`, `lint`, `trivy` | `just pre-commit` |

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
| `clean` ⚠️ | removes `.terraform`, `.terragrunt-cache`, the plan file, `plan.json`, `graph.svg`, `.infracost`; the lock file only with `CLEAN_LOCK=yes`. Leaves the trivy cache alone | `just clean` |
| `cache-clean` ⚠️ | removes the trivy cache volume (`TRIVY_CACHE_VOLUME`) | `just cache-clean` |
| `tfk8s` | converts `input.yaml` to `converted.tf` with [tfk8s](https://github.com/jrhouston/tfk8s) | `just tfk8s` |
| `hook-install` | writes `.git/hooks/pre-commit` that runs `just pre-commit` with this justfile; won't overwrite an existing hook without `CONFIRM=yes` | `just hook-install` |
| `update-self` | updates this justfile, or the imported one, from the latest release (checksum verified) | `just update-self` |
| `help` | same as `just` | `just help` |

## Variables

Set them in the environment, in `.env`, or on the command line (`just NAME=value recipe`). The command line wins, then the environment, then `.env`.

| Variable | Default | Meaning |
| --- | --- | --- |
| `TF_BIN` | `terraform` if on PATH, else `tofu` | binary to run: `terraform`, `tofu` or `terragrunt` |
| `TF_PLAN_FILE` | `tfplan` | plan file written by `plan` and used by `apply` |
| `PLAN_MD` | empty (stdout) | file that `plan-md` writes to |
| `TF_PARALLELISM` | `20` | `-parallelism` for plan/apply/destroy |
| `TF_MORE_ARGS` | `-compact-warnings` | extra flags for plan, apply, destroy and refresh |
| `TF_AUTO_APPROVE` | `false` | `true` adds `-auto-approve` to apply, tapply and destroy, and lets `run-all apply/destroy` run without prompts. CI only |
| `TF_LOCK_PLATFORMS` | `linux_amd64 linux_arm64 darwin_amd64 darwin_arm64 windows_amd64` | platforms for `lock` |
| `CONFIRM` | `no` | `yes` skips confirmation prompts |
| `CLEAN_LOCK` | `no` | `yes` makes `clean` remove `.terraform.lock.hcl` too |
| `CONTAINER_ENGINE` | `podman` if on PATH, else `docker` | engine for the tool containers |
| `TRIVY_CACHE_VOLUME` | `xx-trivy-cache` | named volume mounted at `/root/.cache/trivy`, shared with the docker and helm files |
| `UPDATE_CHANNEL` | `release` | `release` = latest GitHub release, checksum verified; `master` = raw file from master, no checksum |
| `JUST_RELEASE_URL` | `https://github.com/thereisnotime/xxJust/releases/latest/download` | where `update-self` gets `terraform.justfile` and `SHA256SUMS` |
| `JUST_REPOSITORY` | raw `master` URL of this file | what `UPDATE_CHANNEL=master` downloads |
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
.terragrunt-cache/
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

## Terragrunt

Set `TF_BIN=terragrunt` and the recipes run through it. Terragrunt 0.80 and newer get `terragrunt run --tf-forward-stdout -- CMD`, so even commands without a terragrunt shortcut (`workspace`, `providers`, `force-unlock`, ...) work, and the output is not wrapped in terragrunt's log format. Older releases get the command directly (`terragrunt plan`). Terragrunt runs the binary inside `.terragrunt-cache`, so the plan file is passed as an absolute path and still lands next to your `terragrunt.hcl`.

Put the justfile in a unit directory for single-unit work, or at the top of a stack for `run-all`:

```bash
cd live/prod/network
just TF_BIN=terragrunt plan        # terragrunt run -- plan -out=/abs/path/tfplan
just TF_BIN=terragrunt apply

cd live/prod
just TF_BIN=terragrunt run-all plan
CONFIRM=yes just TF_BIN=terragrunt run-all apply
```

`run-all` refuses `apply` and `destroy` unless `CONFIRM=yes`. Terragrunt normally adds `-auto-approve` to every unit under `run --all`; the justfile passes `--no-auto-approve` instead, so you still answer for each unit, unless `TF_AUTO_APPROVE=true` (then it runs with `--non-interactive`).

```mermaid
flowchart LR
    tg["TF_BIN=terragrunt"] --> ver{"terragrunt<br/>>= 0.80?"}
    ver -- yes --> new["terragrunt run --tf-forward-stdout -- CMD"]
    ver -- no --> old["terragrunt CMD"]
    ra["just run-all CMD..."] --> mut{"apply or destroy?"}
    mut -- no --> all["terragrunt run --all -- CMD"]
    mut -- yes --> conf{"CONFIRM=yes?"}
    conf -- no --> stop["refuse"]
    conf -- yes --> aa{"TF_AUTO_APPROVE=true?"}
    aa -- no --> ask["run --all --no-auto-approve<br/>every unit asks"]
    aa -- yes --> ni["run --all --non-interactive"]

    classDef plan fill:#059669,stroke:#047857,color:#fff
    classDef decision fill:#475569,stroke:#334155,color:#fff
    classDef bad fill:#DC2626,stroke:#B91C1C,color:#fff

    class tg,new,old,ra,all,ask,ni plan
    class ver,mut,conf,aa decision
    class stop bad
```

`req` reports the terragrunt version and checks the binary it wraps (`TG_TF_PATH`, otherwise tofu, otherwise terraform).

## Plan as Markdown

`just plan-md` turns the saved plan into Markdown you can paste into a pull request or post from CI:

```markdown
### terraform plan `tfplan`

| Create | Update | Delete | Replace |
| ---: | ---: | ---: | ---: |
| 3 | 0 | 0 | 0 |

| Action | Address |
| --- | --- |
| create | `terraform_data.hello` |
...
<details><summary>Full plan</summary> (the text plan) </details>
```

The table comes from `show -json` through jq and only uses addresses and actions, never values. The text in `<details>` is `show -no-color`, where values marked sensitive (including SOPS secrets that end up in sensitive variables or outputs) show as `(sensitive value)`. Values that are *not* marked sensitive appear as they are, same as in any plan output, so mark your secrets `sensitive = true`. Write to a file with `PLAN_MD=plan.md`.

## Git hooks and pre-commit

`just pre-commit` is a quick gate for commits: `fmt-check`, `validate`, `lint` (tflint) and `trivy`. `validate` needs an initialized directory, so run `just init` once first.

`just hook-install` writes `.git/hooks/pre-commit` (it asks git for the hooks path, so worktrees and `core.hooksPath` work) with a line that runs `just --justfile <this justfile> pre-commit`. It refuses to replace an existing hook unless `CONFIRM=yes`. A repo with several layers can only have one such hook; use the pre-commit framework for that.

With the [pre-commit framework](https://pre-commit.com), use the hooks this repo ships in `.pre-commit-hooks.yaml`. They run `just pre-commit` in the repo root by default; point them at your layer with `args`:

```yaml
repos:
  - repo: https://github.com/thereisnotime/xxJust
    rev: v2.1.0
    hooks:
      - id: xxjust-terraform
        args: [--justfile, live/prod/justfile, pre-commit]
```

```mermaid
flowchart LR
    commit["git commit"] --> hook[".git/hooks/pre-commit<br/>or the pre-commit framework"]
    hook --> pc["just pre-commit"]
    pc --> f["fmt-check"] --> v["validate"] --> l["lint (tflint)"] --> t["trivy"]
    t --> ok["commit goes through"]
    f -. fails .-> no["commit blocked"]
    v -. fails .-> no
    l -. fails .-> no

    classDef core fill:#4F46E5,stroke:#3730A3,color:#fff
    classDef quality fill:#DC2626,stroke:#B91C1C,color:#fff
    classDef maint fill:#475569,stroke:#334155,color:#fff
    classDef good fill:#059669,stroke:#047857,color:#fff

    class commit,hook maint
    class f,v core
    class pc,l,t quality
    class ok good
    class no quality
```

## Unlocking a stuck state

When a run dies while holding the state lock (a killed CI job, a closed laptop), the next plan fails with `Error acquiring the state lock` and prints the lock ID. `just unlock` runs a throwaway `plan -lock-timeout=0s`, reads the ID from that error and, after you confirm, runs `force-unlock` with it. Pass the ID yourself with `just unlock LOCK_ID`.

```mermaid
sequenceDiagram
    autonumber
    participant You
    participant Just as just unlock
    participant TF as terraform / tofu
    participant Backend
    You->>Just: just unlock
    Just->>TF: plan -lock-timeout=0s -refresh=false
    TF->>Backend: acquire lock
    Backend-->>TF: locked (ID, Who, Created)
    TF-->>Just: error with "ID: <lock id>"
    Just->>You: Force-unlock <lock id>? [y/N]
    You->>Just: y (or CONFIRM=yes)
    Just->>TF: force-unlock -force <lock id>
    TF->>Backend: release
```

Only force-unlock when you know the holder is gone. Not every backend can do it: `local` can't release another process's lock, and `pg` uses session advisory locks, which go away with the session but can't be released from outside. The CI test uses the `http` backend (the one GitLab's managed state uses) with a lock left behind by a killed `apply`.

## Update and import

`just update-self` downloads `terraform.justfile` and `SHA256SUMS` from the latest GitHub release, checks the file against its line in `SHA256SUMS`, checks that it has a `JUST_VERSION` line, compares versions with `sort -V`, and replaces the file only when the download is newer. A missing `SHA256SUMS`, a missing entry or a wrong checksum stops it without touching anything. `UPDATE_CHANNEL=master` takes the raw file from the master branch instead, without a checksum (it warns about that).

In a repo with many layers you can keep one copy and import it from small stubs. `update-self` then updates the imported file, not the stub:

```just
# live/prod/justfile
import '../../justfiles/terraform.just'
```

```mermaid
flowchart LR
    stub["live/prod/justfile<br/>import '../../justfiles/terraform.just'"] --> shared["justfiles/terraform.just<br/>JUST_VERSION := 2.1.0"]
    upd["just update-self"] --> ch{"UPDATE_CHANNEL"}
    ch -- release --> dl["download terraform.justfile<br/>and SHA256SUMS"]
    ch -- master --> raw["download the raw file<br/>(warns: no checksum)"]
    dl --> sum{"checksum<br/>matches?"}
    sum -- no --> stop["stop, nothing changed"]
    sum -- yes --> chk{"has<br/>JUST_VERSION?"}
    raw --> chk
    chk -- no --> stop
    chk -- yes --> cmp{"newer?<br/>sort -V"}
    cmp -- no --> keep["already up to date"]
    cmp -- yes --> write["overwrite the file that<br/>defines update-self"]
    write --> shared

    classDef maint fill:#475569,stroke:#334155,color:#fff
    classDef file fill:#334155,stroke:#1E293B,color:#fff
    classDef bad fill:#DC2626,stroke:#B91C1C,color:#fff
    classDef good fill:#059669,stroke:#047857,color:#fff

    class upd,ch,dl,raw,sum,chk,cmp maint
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
- **Old clients update fine:** a 1.x or 2.0 `update-self` reads the `JUST_VERSION` line from the master branch and upgrades; from 2.1 on, updates come from verified releases.
