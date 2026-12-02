# docker

A justfile for container image projects. It builds with OCI labels and a git SHA tag, tests the image with container-structure-test, scans it with trivy, writes an SBOM, pushes it, and drives compose. Podman is used when it is installed, docker otherwise.

Same recipes as the [xxMake docker Makefile](https://github.com/thereisnotime/xxMake/tree/master/docker).

- [Install](#install)
- [Pipeline](#pipeline)
- [Recipes](#recipes)
- [Variables](#variables)
- [Podman notes](#podman-notes)
- [Git hooks and pre-commit](#git-hooks-and-pre-commit)
- [Update and import](#update-and-import)
- [Migrating from 1.x](#migrating-from-1x)

## Install

Put the file next to your `Dockerfile`:

```bash
curl -fsSL https://raw.githubusercontent.com/thereisnotime/xxJust/master/docker/justfile -o justfile
just          # grouped list of recipes
just req      # check the engine and its socket
```

The image name defaults to the project directory name in lowercase. Override anything from the environment, `.env` or the command line:

```bash
just IMAGE_TAG=dev build
REGISTRY=ghcr.io IMAGE_NAME=me/app just push
```

## Pipeline

```mermaid
flowchart LR
    lint["just lint<br/>hadolint"] --> build["just build<br/>OCI labels + git SHA tag"]
    build --> test["just test<br/>container-structure-test"]
    test --> scan["just scan / trivy<br/>vulnerabilities"]
    test --> sbom["just sbom<br/>sbom.cdx.json"]
    scan --> tag["just tag"] --> push["just push<br/>IMAGE_TAG + git SHA"]
    sbom --> tag

    hook["git commit<br/>just pre-commit"] --> lint
    build --> run["just run / build-run<br/>+ RUN_ARGS"]
    build --> shell["just shell"]
    run --> exec["just exec"]
    build --> dive["just dive<br/>layer efficiency"]

    up["just up"] --> logs["just logs / ps"] --> down["just down"]

    classDef build fill:#4F46E5,stroke:#3730A3,color:#fff
    classDef run fill:#059669,stroke:#047857,color:#fff
    classDef registry fill:#0891B2,stroke:#0E7490,color:#fff
    classDef quality fill:#DC2626,stroke:#B91C1C,color:#fff
    classDef compose fill:#7C3AED,stroke:#6D28D9,color:#fff

    class build build
    class run,shell,exec run
    class tag,push registry
    class lint,test,scan,sbom,dive,hook quality
    class up,logs,down compose
```

`just all` runs lint, build, test and scan in that order.

## Recipes

```mermaid
flowchart TB
    subgraph Build
        direction LR
        b1["build"] ~~~ b2["build-nc"] ~~~ b3["build-multi"] ~~~ b4["all"]
    end
    subgraph Run
        direction LR
        r1["run"] ~~~ r2["build-run"] ~~~ r3["shell"] ~~~ r4["exec"]
    end
    subgraph Registry
        direction LR
        g1["login"] ~~~ g2["tag"] ~~~ g3["push"] ~~~ g4["pull"]
    end
    subgraph QS["Quality & Security"]
        direction LR
        q1["lint"] ~~~ q2["megalint"] ~~~ q3["test"] ~~~ q4["trivy / scan"]
        q5["sbom"] ~~~ q6["dive"] ~~~ q7["history"] ~~~ q8["size"] ~~~ q9["pre-commit"]
    end
    subgraph Compose
        direction LR
        c1["up"] ~~~ c2["down"] ~~~ c3["logs"] ~~~ c4["ps"]
    end
    subgraph Maintenance
        direction LR
        m1["clean"] ~~~ m2["prune"] ~~~ m3["cache-clean"] ~~~ m4["version"] ~~~ m5["req"]
        m6["hook-install"] ~~~ m7["update-self"] ~~~ m8["help"]
    end

    Build ~~~ Run ~~~ Registry ~~~ QS ~~~ Compose ~~~ Maintenance

    classDef build fill:#4F46E5,stroke:#3730A3,color:#fff
    classDef run fill:#059669,stroke:#047857,color:#fff
    classDef registry fill:#0891B2,stroke:#0E7490,color:#fff
    classDef quality fill:#DC2626,stroke:#B91C1C,color:#fff
    classDef compose fill:#7C3AED,stroke:#6D28D9,color:#fff
    classDef maint fill:#475569,stroke:#334155,color:#fff

    class b1,b2,b3,b4 build
    class r1,r2,r3,r4 run
    class g1,g2,g3,g4 registry
    class q1,q2,q3,q4,q5,q6,q7,q8,q9 quality
    class c1,c2,c3,c4 compose
    class m1,m2,m3,m4,m5,m6,m7,m8 maint
```

Recipes marked ⚠️ ask for confirmation first; `CONFIRM=yes` skips the prompt.

### Build

| Recipe | What it does | Example |
| --- | --- | --- |
| `build` | builds `IMAGE_NAME:IMAGE_TAG` (and `:GIT_SHA`) with `org.opencontainers.image.revision/created/source` labels | `just build` |
| `build-nc` | build without the layer cache | `just build-nc` |
| `build-multi` | builds for `PLATFORMS` (podman: `--manifest`, docker: `buildx`) | `just BUILD_ARGS=--push build-multi` |
| `all` | lint, build, test, scan | `just all` |

With podman, `build-multi` creates a manifest list named `REGISTRY/IMAGE_NAME:IMAGE_TAG`; push it with `podman manifest push --all <ref>`. With docker, buildx usually needs `BUILD_ARGS=--push` (or the containerd image store) to keep a multi-platform result.

### Run

| Recipe | What it does | Example |
| --- | --- | --- |
| `run [CMD...]` | runs the image as `CONTAINER_NAME` with `RUN_ARGS` and removes it on exit | `just RUN_ARGS="-p 8080:80 -e DEBUG=1" run` |
| `build-run [CMD...]` | build, then run (with `RUN_ARGS`) | `just build-run` |
| `shell` | new container with `--entrypoint sh` (with `RUN_ARGS`) | `just RUN_ARGS="-v ./data:/data" shell` |
| `exec [CMD...]` | exec into the running `CONTAINER_NAME` (default `sh`) | `just exec ps aux` |

### Registry

| Recipe | What it does | Example |
| --- | --- | --- |
| `login` | log in to `REGISTRY` | `just login` |
| `tag` | tags the local image as `REGISTRY/IMAGE_NAME:IMAGE_TAG` and `:GIT_SHA` | `just tag` |
| `push` | tag, then push both tags | `just REGISTRY=ghcr.io IMAGE_NAME=me/app push` |
| `pull` | pull `REGISTRY/IMAGE_NAME:IMAGE_TAG` and tag it locally | `just pull` |

A local registry without TLS (for example `registry:2` on `localhost:5000`): docker allows `localhost` out of the box, podman wants `REGISTRY_TLS_VERIFY=false`, which adds `--tls-verify=false` to `login`, `push` and `pull` (docker ignores the setting):

```bash
podman run -d --name registry -p 5000:5000 docker.io/library/registry:2
just REGISTRY=localhost:5000/team REGISTRY_TLS_VERIFY=false build push
```

### Quality & Security

| Recipe | What it does | Example |
| --- | --- | --- |
| `lint` | hadolint on `DOCKERFILE` (picks up `.hadolint.yaml`) | `just lint` |
| `megalint` | MegaLinter on the whole git repo (slow) | `just megalint` |
| `test` | container-structure-test with `tests/test.yml` | `just test` |
| `trivy` / `scan` | vulnerability scan of the image (DB cached in `TRIVY_CACHE_VOLUME`) | `just scan` |
| `sbom` | CycloneDX SBOM to `sbom.cdx.json` | `just sbom` |
| `dive` | layer efficiency check in CI mode | `just dive` |
| `history` | layer history | `just history` |
| `size` | image size | `just size` |
| `pre-commit` | fast gate for git hooks: `lint` (hadolint) | `just pre-commit` |

A minimal `tests/test.yml`:

```yaml
schemaVersion: 2.0.0
commandTests:
  - name: app starts
    command: my-app
    args: ["--version"]
    expectedOutput: ["my-app"]
```

### Compose

All of them use `CONTAINER_ENGINE compose -f COMPOSE_FILE`.

| Recipe | What it does | Example |
| --- | --- | --- |
| `up` | start in the background | `just up` |
| `down` | stop and remove | `just down` |
| `logs` | follow logs | `just logs` |
| `ps` | list containers | `just ps` |

### Maintenance

| Recipe | What it does | Example |
| --- | --- | --- |
| `clean` ⚠️ | removes the tags this file creates (local, registry and SHA tags) | `just clean` |
| `prune` ⚠️ | removes dangling images and stopped containers | `CONFIRM=yes just prune` |
| `cache-clean` ⚠️ | removes the trivy cache volume (`TRIVY_CACHE_VOLUME`); `clean` and `prune` leave it alone | `just cache-clean` |
| `version` | justfile and engine versions | `just version` |
| `req` | checks the engine, its socket, git and curl | `just req` |
| `hook-install` | writes `.git/hooks/pre-commit` that runs `just pre-commit` with this justfile; won't overwrite an existing hook without `CONFIRM=yes` | `just hook-install` |
| `update-self` | updates this justfile, or the imported one, from the latest release (checksum verified) | `just update-self` |
| `help` | same as `just` | `just help` |

## Variables

Set them in the environment, in `.env`, or on the command line (`just NAME=value recipe`).

| Variable | Default | Meaning |
| --- | --- | --- |
| `IMAGE_NAME` | project directory name, lowercased | image name |
| `IMAGE_TAG` | `latest` | image tag |
| `REGISTRY` | `docker.io` | registry; full ref is `REGISTRY/IMAGE_NAME:IMAGE_TAG` |
| `DOCKERFILE` | `Dockerfile` | Dockerfile path |
| `BUILD_CONTEXT` | `.` | build context |
| `BUILD_ARGS` | empty | extra build flags, e.g. `--build-arg V=1 --target prod` |
| `PLATFORMS` | `linux/amd64,linux/arm64` | platforms for `build-multi` |
| `GIT_SHA` | `git rev-parse --short HEAD` | extra tag and revision label; empty outside git |
| `COMPOSE_FILE` | `compose.yaml` | compose file |
| `CONTAINER_NAME` | `IMAGE_NAME` | container name for `run` and `exec` |
| `RUN_ARGS` | empty | extra flags for `run`, `build-run` and `shell` (ports, env, volumes), e.g. `-p 8080:80 -e X=1` |
| `REGISTRY_TLS_VERIFY` | `true` | `false` adds `--tls-verify=false` to podman `login`/`push`/`pull`; ignored by docker |
| `TRIVY_CACHE_VOLUME` | `xx-trivy-cache` | named volume mounted at `/root/.cache/trivy` for `trivy` and `sbom`, shared with the terraform and helm files |
| `UPDATE_CHANNEL` | `release` | `release` = latest GitHub release, checksum verified; `master` = raw file from master, no checksum |
| `JUST_RELEASE_URL` | `https://github.com/thereisnotime/xxJust/releases/latest/download` | where `update-self` gets `docker.justfile` and `SHA256SUMS` |
| `JUST_REPOSITORY` | raw `master` URL of this file | what `UPDATE_CHANNEL=master` downloads |
| `CONTAINER_ENGINE` | `podman` if on PATH, else `docker` | engine |
| `CONTAINER_SOCK` | podman: `$XDG_RUNTIME_DIR/podman/podman.sock` (or `/run/podman/podman.sock`); docker: `/var/run/docker.sock` | engine socket for tools that need it |
| `CONFIRM` | `no` | `yes` skips confirmation prompts |
| `NO_COLOR` | unset | turns colors off (also off when stdout is not a terminal) |
| `HADOLINT_IMAGE` | `docker.io/hadolint/hadolint:v2.15.1` | tool image |
| `CST_IMAGE` | `ghcr.io/googlecontainertools/container-structure-test:1.22.1` | tool image |
| `TRIVY_IMAGE` | `docker.io/aquasec/trivy:0.77.0` | tool image |
| `DIVE_IMAGE` | `docker.io/wagoodman/dive:v0.13` | tool image |
| `MEGALINTER_IMAGE` | `ghcr.io/oxsecurity/megalinter:v10` | tool image |

## Podman notes

- `test` talks to the engine API, so with podman it needs the user socket:

  ```bash
  systemctl --user enable --now podman.socket
  ```

  `just req` tells you whether the socket is there.
- `trivy`, `sbom` and `dive` don't need the socket with podman: the image is saved to a tar in a temp dir and scanned from there.
- Local podman images are named `localhost/IMAGE_NAME:TAG`; the recipes refer to them as `IMAGE_NAME:TAG`, which podman resolves.
- Tool containers run with `--security-opt label=disable`, so mounts work on SELinux hosts without relabeling your files.
- `trivy` and `sbom` keep the vulnerability DB in the `xx-trivy-cache` volume, so only the first scan downloads it. `just cache-clean` drops it.
- `just up/down/ps/logs` use `podman compose`, which needs a compose provider (docker-compose or podman-compose) and the podman socket.

## Git hooks and pre-commit

`just pre-commit` runs hadolint on `DOCKERFILE`. `just hook-install` writes `.git/hooks/pre-commit` so it runs before every commit (it won't replace an existing hook without `CONFIRM=yes`). With the [pre-commit framework](https://pre-commit.com) use the `xxjust-docker` hook from this repo:

```yaml
repos:
  - repo: https://github.com/thereisnotime/xxJust
    rev: v2.1.0
    hooks:
      - id: xxjust-docker
        args: [--justfile, images/api/justfile, pre-commit]
```

## Update and import

`just update-self` downloads `docker.justfile` and `SHA256SUMS` from the latest GitHub release, verifies the checksum, compares versions with `sort -V`, and replaces the file only when it is newer. Without a matching checksum it stops and changes nothing. `UPDATE_CHANNEL=master` takes the raw file from master instead, without a checksum. If you import the file from a stub (`import '../justfiles/docker.just'`), the imported file is the one that gets updated. The [terraform README](../terraform/README.md#update-and-import) has a diagram of the flow.

## Migrating from 1.x

- **Podman first.** Every recipe goes through `CONTAINER_ENGINE`; set it to `docker` to keep the old behavior.
- **Defaults changed:** `IMAGE_NAME` is the directory name instead of `tempimage`, and `REGISTRY` is `docker.io` instead of `hub.docker.com` (which was never a registry host).
- **`lint` is hadolint now.** MegaLinter moved to `megalint`.
- **`dive`** analyzes the image you built instead of rebuilding it.
- **`clean`** actually removes the image tags now, after asking.
- **New:** `build-nc`, `build-multi`, `shell`, `exec`, `login`, `tag`, `sbom`, `history`, `size`, `scan`, compose recipes, `prune`, `version`, `req`.
- **Old clients update fine:** a 1.x or 2.0 `update-self` reads the `JUST_VERSION` line from the master branch and upgrades; from 2.1 on, updates come from verified releases.
