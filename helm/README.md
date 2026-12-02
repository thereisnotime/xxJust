# helm

A justfile for Helm charts and releases. It lints, renders and validates charts, installs them with a diff and a confirmation first, refuses to touch a cluster unless you name the kube context, decrypts SOPS values files on the fly, and packages and pushes charts to OCI registries.

Works with Helm 3 (3.8+) and Helm 4. Same recipes as the [xxMake helm Makefile](https://github.com/thereisnotime/xxMake/tree/master/helm).

- [Install](#install)
- [Cluster safety](#cluster-safety)
- [Recipes](#recipes)
- [Variables](#variables)
- [Secrets with SOPS](#secrets-with-sops)
- [pre-commit](#pre-commit)
- [Update and import](#update-and-import)

## Install

Put the file next to your `Chart.yaml` (or anywhere, and point `CHART` at the chart):

```bash
curl -fsSL https://github.com/thereisnotime/xxJust/releases/latest/download/helm.justfile -o justfile
just          # grouped list of recipes
just req      # check helm, timeout, the container engine and optional tools
```

Then put the cluster settings in `.env`:

```bash
KUBE_CONTEXT=kind-dev
NAMESPACE=web
```

`CHART` can also be a chart reference, so the same file can deploy a third-party chart with your values:

```bash
just CHART=oci://ghcr.io/stefanprodan/charts/podinfo RELEASE=podinfo HELM_MORE_ARGS="--version 6.17.0" diff
```

## Cluster safety

Every recipe that talks to a cluster (diff, dry-run, install, rollback, uninstall, status, history, values, manifest, test) needs `KUBE_CONTEXT` and passes it as `--kube-context`. There is no default and no fallback to the current kubectl context, so switching contexts in another terminal can never redirect a deploy. Each call runs under `timeout HELM_CMD_TIMEOUT` (300s by default), so an unreachable API server fails instead of hanging. Before anything that changes the cluster, the recipe prints `context=<ctx> namespace=<ns> release=<rel>`.

```mermaid
flowchart LR
    lint["just lint<br/>helm lint --strict"] --> tpl["just template"] --> kc["just kubeconform"]
    kc --> ctx{"KUBE_CONTEXT<br/>set?"}
    ctx -- no --> stop["refuse, never use<br/>the current context"]
    ctx -- yes --> dry["just dry-run<br/>--dry-run=server"]
    dry --> inst["just install"]
    inst --> diff["helm diff<br/>(if the plugin is there)"]
    diff --> ask{"context=... namespace=... release=...<br/>install? y/N"}
    ask -- yes --> up["upgrade --install --wait<br/>--atomic / --rollback-on-failure"]
    ask -- no --> abort["aborted, nothing changed"]
    up --> test["just test"]
    up -. "something broke" .-> rb["just rollback [REV]"]

    classDef core fill:#4F46E5,stroke:#3730A3,color:#fff
    classDef release fill:#059669,stroke:#047857,color:#fff
    classDef quality fill:#DC2626,stroke:#B91C1C,color:#fff
    classDef helm fill:#0F766E,stroke:#115E59,color:#fff
    classDef decision fill:#475569,stroke:#334155,color:#fff
    classDef bad fill:#991B1B,stroke:#7F1D1D,color:#fff

    class lint,tpl core
    class kc quality
    class dry,inst,test,rb release
    class diff,up helm
    class ctx,ask decision
    class stop,abort bad
```

`install` is `upgrade --install`, so it is also the upgrade. On Helm 4 it uses `--rollback-on-failure`, on Helm 3 `--atomic` (same thing, renamed), plus `--wait`, `--timeout HELM_TIMEOUT` and `--create-namespace`. Set `HELM_CMD_TIMEOUT` higher than `HELM_TIMEOUT` for slow rollouts, so Helm's own rollback has time to run.

## Recipes

```mermaid
flowchart TB
    subgraph Core
        direction LR
        c1["deps"] ~~~ c2["deps-update"] ~~~ c3["lint"] ~~~ c4["template"] ~~~ c5["version"] ~~~ c6["req"]
    end
    subgraph Release
        direction LR
        r1["diff"] ~~~ r2["dry-run"] ~~~ r3["install"] ~~~ r4["rollback"] ~~~ r5["uninstall"]
        r6["status"] ~~~ r7["history"] ~~~ r8["values"] ~~~ r9["manifest"] ~~~ r10["test"]
    end
    subgraph SOPS["Secrets (SOPS)"]
        direction LR
        x1["sops-files"] ~~~ x2["sops-check"] ~~~ x3["sops-edit"] ~~~ x4["sops-encrypt"] ~~~ x5["sops-decrypt"]
    end
    subgraph QS["Quality & Security"]
        direction LR
        q1["kubeconform"] ~~~ q2["trivy"] ~~~ q3["checkov"] ~~~ q4["scan"]
    end
    subgraph Package
        direction LR
        p1["package"] ~~~ p2["push"] ~~~ p3["registry-login"]
    end
    subgraph Docs
        direction LR
        d1["docs"]
    end
    subgraph Maintenance
        direction LR
        m1["pre-commit"] ~~~ m2["hook-install"] ~~~ m3["clean"] ~~~ m4["update-self"] ~~~ m5["help"]
    end

    Core ~~~ Release ~~~ SOPS ~~~ QS ~~~ Package ~~~ Docs ~~~ Maintenance

    classDef core fill:#4F46E5,stroke:#3730A3,color:#fff
    classDef release fill:#059669,stroke:#047857,color:#fff
    classDef sops fill:#CA8A04,stroke:#A16207,color:#fff
    classDef quality fill:#DC2626,stroke:#B91C1C,color:#fff
    classDef package fill:#0F766E,stroke:#115E59,color:#fff
    classDef docs fill:#DB2777,stroke:#BE185D,color:#fff
    classDef maint fill:#475569,stroke:#334155,color:#fff

    class c1,c2,c3,c4,c5,c6 core
    class r1,r2,r3,r4,r5,r6,r7,r8,r9,r10 release
    class x1,x2,x3,x4,x5 sops
    class q1,q2,q3,q4 quality
    class p1,p2,p3 package
    class d1 docs
    class m1,m2,m3,m4,m5 maint
```

Recipes marked ⚠️ ask for confirmation first; set `CONFIRM=yes` to skip the prompt (for scripts and CI). Recipes marked 🔒 need `KUBE_CONTEXT`.

### Core

| Recipe | What it does | Example |
| --- | --- | --- |
| `deps` | `dependency build` from `Chart.lock`, or `dependency update` when there is no lock yet | `just deps` |
| `deps-update` | `dependency update`, rewrites `Chart.lock` | `just deps-update` |
| `lint` | `helm lint --strict` with the values files | `just lint` |
| `template` | render to stdout, or into a directory with `OUT=dir` | `just OUT=rendered template` |
| `version` | justfile and helm versions | `just version` |
| `req` | checks helm (>= 3.8), `timeout`, the container engine, the helm-diff plugin and optional tools | `just req` |

### Release

| Recipe | What it does | Example |
| --- | --- | --- |
| `diff` 🔒 | `helm diff upgrade --install` (needs the [helm-diff](https://github.com/databus23/helm-diff) plugin) | `just diff` |
| `dry-run` 🔒 | `upgrade --install --dry-run=server` | `just dry-run` |
| `install` ⚠️🔒 | diff (when helm-diff is installed), confirm, then `upgrade --install --wait` with rollback on failure | `just install` |
| `rollback [REV]` ⚠️🔒 | roll back to REV, or to the previous revision | `just rollback 3` |
| `uninstall` ⚠️🔒 | `helm uninstall --wait` | `just uninstall` |
| `status` 🔒 | release status | `just status` |
| `history` 🔒 | release history | `just history` |
| `values` 🔒 | `get values` of the deployed release (may include secrets) | `just values` |
| `manifest` 🔒 | `get manifest` of the deployed release | `just manifest` |
| `test` 🔒 | `helm test --logs` | `just test` |

Install helm-diff with `helm plugin install https://github.com/databus23/helm-diff` (on Helm 4 add `--verify=false`, the plugin is not signed).

### Secrets (SOPS)

| Recipe | What it does | Example |
| --- | --- | --- |
| `sops-files` | lists detected encrypted values files and whether the current key opens them (never prints contents) | `just sops-files` |
| `sops-check` | fails if sops is missing or any detected file cannot be decrypted | `just sops-check` |
| `sops-edit FILE` | `sops edit` | `just sops-edit secrets.sops.yaml` |
| `sops-encrypt FILE` | encrypt in place with your `.sops.yaml` rules; refuses already-encrypted files | `just sops-encrypt secrets.sops.yaml` |
| `sops-decrypt FILE` ⚠️ | print the decrypted file to stdout, never to disk | `just sops-decrypt secrets.sops.yaml` |

### Quality & Security

All of these run in containers through `CONTAINER_ENGINE`.

| Recipe | What it does | Example |
| --- | --- | --- |
| `kubeconform` | `template` piped into kubeconform `-strict -summary -ignore-missing-schemas` for `KUBECONFORM_K8S_VERSION` | `just kubeconform` |
| `trivy` | `trivy config` on the chart (DB cached in the `TRIVY_CACHE_VOLUME` volume) | `just trivy` |
| `checkov` | checkov `--framework helm` | `just checkov` |
| `scan` | `lint` + `kubeconform` + `trivy` | `just scan` |

CRDs have no schema in kubeconform's default catalog, so they are skipped rather than failed.

### Package

| Recipe | What it does | Example |
| --- | --- | --- |
| `package` | `helm package` into `dist/` | `just package` |
| `push` | `helm push dist/*.tgz oci://CHART_REGISTRY` | `just CHART_REGISTRY=ghcr.io/me/charts push` |
| `registry-login` | `helm registry login` to the `CHART_REGISTRY` host | `just CHART_REGISTRY=ghcr.io/me/charts registry-login` |

A registry without TLS (say `registry:2` on localhost) needs `HELM_REGISTRY_ARGS=--plain-http`.

### Docs

| Recipe | What it does | Example |
| --- | --- | --- |
| `docs` | writes the chart `README.md` with [helm-docs](https://github.com/norwoodj/helm-docs) (`# --` comments in `values.yaml` become the descriptions) | `just docs` |

### Maintenance

| Recipe | What it does | Example |
| --- | --- | --- |
| `pre-commit` | fast local gate: `lint` + `kubeconform` | `just pre-commit` |
| `hook-install` | writes `.git/hooks/pre-commit` that runs `just pre-commit`; refuses to overwrite a hook unless `CONFIRM=yes` | `just hook-install` |
| `clean` ⚠️ | removes `dist/` and the `OUT` dir; `charts/*.tgz` only with `CLEAN_DEPS=yes` | `just CLEAN_DEPS=yes clean` |
| `update-self` | updates this justfile, or the imported one, from the latest release (checksum verified) | `just update-self` |
| `help` | same as `just` | `just help` |

## Variables

Set them in the environment, in `.env`, or on the command line (`just NAME=value recipe`). The command line wins, then the environment, then `.env`.

| Variable | Default | Meaning |
| --- | --- | --- |
| `HELM_BIN` | `helm` | Helm 3 or 4 binary |
| `CHART` | `.` | chart directory, or a reference (`oci://...`, `repo/name`) |
| `RELEASE` | `name` from `Chart.yaml`, else the chart directory name | release name |
| `NAMESPACE` | `default` | namespace (created on install if missing) |
| `KUBE_CONTEXT` | none | kube context for every cluster recipe. Required, never guessed |
| `VALUES_FILES` | empty | extra values files, space-separated, passed as `-f` in order after `values.yaml` (which is always used first when it exists). Encrypted ones are decrypted first |
| `HELM_TIMEOUT` | `5m` | Helm's `--timeout` for install, rollback, uninstall and test |
| `HELM_CMD_TIMEOUT` | `300s` | hard limit (coreutils `timeout`) for every cluster call |
| `HELM_MORE_ARGS` | empty | extra flags for template, kubeconform, diff, dry-run and install, e.g. `--version 1.2.3 --set image.tag=dev` |
| `CHART_REGISTRY` | empty | OCI registry for `push` and `registry-login`, e.g. `ghcr.io/me/charts` |
| `HELM_REGISTRY_ARGS` | empty | extra flags for `push` and `registry-login`, e.g. `--plain-http` for a local registry |
| `KUBECONFORM_K8S_VERSION` | `1.37.0` | Kubernetes version kubeconform validates against |
| `OUT` | empty | directory `template` renders into (and `clean` removes) |
| `CONFIRM` | `no` | `yes` skips confirmation prompts |
| `CLEAN_DEPS` | `no` | `yes` makes `clean` remove `charts/*.tgz` too |
| `CONTAINER_ENGINE` | `podman` if on PATH, else `docker` | engine for the tool containers |
| `SOPS_DECRYPT` | `auto` | `auto`, `true` (required) or `false` (off) |
| `SOPS_VALUES_FILES` | auto-detected | space-separated encrypted values files to decrypt and pass as `-f` |
| `UPDATE_CHANNEL` | `release` | `release` (checksum verified) or `master` (raw file, no checksum) |
| `JUST_RELEASE_URL` | `https://github.com/thereisnotime/xxJust/releases/latest/download` | where `update-self` gets `helm.justfile` and `SHA256SUMS` |
| `JUST_REPOSITORY` | raw `master/helm/justfile` URL | what `update-self` fetches with `UPDATE_CHANNEL=master` |
| `NO_COLOR` | unset | set to anything to turn colors off (they are also off when stdout is not a terminal) |
| `KUBECONFORM_IMAGE` | `ghcr.io/yannh/kubeconform:v0.8.0` | tool image |
| `TRIVY_IMAGE` | `docker.io/aquasec/trivy:0.77.0` | tool image |
| `TRIVY_CACHE_VOLUME` | `xx-trivy-cache` | named volume for the trivy DB, shared with the docker and terraform justfiles |
| `CHECKOV_IMAGE` | `docker.io/bridgecrew/checkov:3` | tool image |
| `HELMDOCS_IMAGE` | `docker.io/jnorwood/helm-docs:v1.15.1` | tool image |

Example `.env`:

```bash
KUBE_CONTEXT=prod-eu1
NAMESPACE=shop
VALUES_FILES=values-prod.yaml
SOPS_AGE_KEY_FILE=~/.config/sops/age/prod.txt
```

With rootless podman nothing else is needed. The tool containers get the chart mounted with `--security-opt label=disable`, which works with and without SELinux.

## Secrets with SOPS

[SOPS](https://getsops.io) keys go in `.env` (or your environment), and the justfile hands them to sops. Anything sops understands works: `SOPS_AGE_KEY_FILE`, `SOPS_AGE_KEY`, `SOPS_AGE_SSH_PRIVATE_KEY_FILE`, `SOPS_KMS_ARN`, `SOPS_PGP_FP`, `GNUPGHOME`, plus the usual AWS/GCP/Azure credentials for KMS. Use an absolute path or `~/...` for key files; a leading `~` is expanded for you. The helm-secrets plugin is not needed.

Values files named `*.sops.yaml`, `*.enc.yaml` or `secrets*.yaml` (and `.yml`) that carry sops metadata are found automatically, or list them in `SOPS_VALUES_FILES`. An encrypted file listed in `VALUES_FILES` is decrypted too, in its place in the order. Before lint, template, kubeconform, diff, dry-run and install, each one is decrypted into a private temp dir (`$XDG_RUNTIME_DIR` when available, mode 700) and passed as `-f` after the plain values files. The dir is removed when the recipe exits, also on errors and Ctrl+C.

`SOPS_DECRYPT=auto` (default) decrypts when it finds encrypted files and warns if it can't. `true` makes it required: a missing sops binary, a wrong key or an undecryptable file stops the recipe. `false` turns all of it off.

```mermaid
sequenceDiagram
    autonumber
    participant Env as .env
    participant Just as just install
    participant Sops as sops
    participant Tmp as private temp dir
    participant Helm as helm
    Env->>Just: SOPS_AGE_KEY_FILE=~/... and KUBE_CONTEXT
    Just->>Just: expand ~ and export the key
    Just->>Sops: decrypt secrets.sops.yaml
    Sops->>Tmp: 1-secrets.sops.yaml (mode 600)
    Just->>Helm: diff, then upgrade --install -f values.yaml -f tmp/1-secrets.sops.yaml --kube-context ...
    Helm-->>Just: release deployed
    Just->>Tmp: rm -rf on exit, error or Ctrl+C
```

Getting started with age:

```bash
age-keygen -o ~/.config/sops/age/keys.txt
cat > .sops.yaml <<'EOF'
creation_rules:
  - age: age1...your-public-key...
EOF
printf 'db:\n  password: hunter2\n' > secrets.sops.yaml
just sops-encrypt secrets.sops.yaml
just sops-check
just install
```

The output of `template`, `dry-run` and `values` contains the decrypted values (Secrets are only base64-encoded), and `template` / `dry-run` print a warning to stderr when SOPS is active. Don't commit `OUT` directories. helm-diff masks Secret data in its output. Keep the encrypted files out of the packaged chart with `.helmignore`:

```gitignore
# .helmignore
*.sops.yaml
*.enc.yaml
secrets*.yaml
.sops.yaml
.env
justfile
dist/
```

And in `.gitignore`: `dist/`, `rendered/` (or your `OUT`), `*.dec.*`, `.env`.

Never run these recipes with `set -x` or `just --verbose` while secrets are in play.

## pre-commit

`just pre-commit` runs `lint` and `kubeconform`, fast enough for every commit. `just hook-install` writes `.git/hooks/pre-commit` for you:

```bash
#!/usr/bin/env bash
# Installed by xxJust helm justfile (just hook-install)
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
exec just --justfile charts/web/justfile pre-commit
```

It refuses to replace an existing hook unless you pass `CONFIRM=yes`. If you use the [pre-commit](https://pre-commit.com) framework instead, the repo root ships a `.pre-commit-hooks.yaml` with an `xxjust-helm` hook.

## Update and import

`just update-self` downloads `helm.justfile` and `SHA256SUMS` from the latest GitHub release, checks the checksum, compares versions with `sort -V`, and replaces the file only when the release is newer. A missing `SHA256SUMS` or a checksum mismatch stops it without touching anything. `UPDATE_CHANNEL=master` fetches the raw file from the master branch instead, without a checksum (it says so).

In a repo with many charts you can keep one copy and import it from small stubs. `update-self` then updates the imported file, not the stub:

```just
# charts/web/justfile
import '../../justfiles/helm.just'
```

```mermaid
flowchart LR
    stub["charts/web/justfile<br/>import '../../justfiles/helm.just'"] --> shared["justfiles/helm.just<br/>JUST_VERSION := 2.1.0"]
    upd["just update-self"] --> ch{"UPDATE_CHANNEL"}
    ch -- release --> dl["download helm.justfile<br/>and SHA256SUMS"]
    ch -- master --> raw["download the raw file<br/>(warning: no checksum)"]
    dl --> sum{"sha256sum -c<br/>matches?"}
    sum -- "no, or SHA256SUMS missing" --> stop["stop, nothing changed"]
    sum -- yes --> cmp{"newer?<br/>sort -V"}
    raw --> cmp
    cmp -- no --> keep["already up to date"]
    cmp -- yes --> write["overwrite the file that<br/>defines update-self"]
    write --> shared

    classDef maint fill:#475569,stroke:#334155,color:#fff
    classDef file fill:#0F766E,stroke:#115E59,color:#fff
    classDef bad fill:#DC2626,stroke:#B91C1C,color:#fff
    classDef good fill:#059669,stroke:#047857,color:#fff
    classDef warn fill:#CA8A04,stroke:#A16207,color:#fff

    class upd,ch,dl,sum,cmp maint
    class stub,shared file
    class stop bad
    class raw warn
    class keep,write good
```
