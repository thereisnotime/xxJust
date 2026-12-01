# docker

A justfile for container image projects. It builds with OCI labels and a git SHA tag, tests the image with container-structure-test, scans it with trivy, writes an SBOM, pushes it, and drives compose. Podman is used when it is installed, docker otherwise.

Same recipes as the [xxMake docker Makefile](https://github.com/thereisnotime/xxMake/tree/master/docker).

- [Install](#install)
- [Pipeline](#pipeline)
- [Recipes](#recipes)
- [Variables](#variables)
- [Podman notes](#podman-notes)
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

    build --> run["just run / build-run"]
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
    class lint,test,scan,sbom,dive quality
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
        q5["sbom"] ~~~ q6["dive"] ~~~ q7["history"] ~~~ q8["size"]
    end
    subgraph Compose
        direction LR
        c1["up"] ~~~ c2["down"] ~~~ c3["logs"] ~~~ c4["ps"]
    end
    subgraph Maintenance
        direction LR
        m1["clean"] ~~~ m2["prune"] ~~~ m3["version"] ~~~ m4["req"] ~~~ m5["update-self"] ~~~ m6["help"]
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
    class q1,q2,q3,q4,q5,q6,q7,q8 quality
    class c1,c2,c3,c4 compose
    class m1,m2,m3,m4,m5,m6 maint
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
| `run [CMD...]` | runs the image as `CONTAINER_NAME` and removes it on exit | `just run sh -c 'id'` |
| `build-run [CMD...]` | build, then run | `just build-run` |
| `shell` | new container with `--entrypoint sh` | `just shell` |
| `exec [CMD...]` | exec into the running `CONTAINER_NAME` (default `sh`) | `just exec ps aux` |

### Registry

| Recipe | What it does | Example |
| --- | --- | --- |
| `login` | log in to `REGISTRY` | `just login` |
| `tag` | tags the local image as `REGISTRY/IMAGE_NAME:IMAGE_TAG` and `:GIT_SHA` | `just tag` |
| `push` | tag, then push both tags | `just REGISTRY=ghcr.io IMAGE_NAME=me/app push` |
| `pull` | pull `REGISTRY/IMAGE_NAME:IMAGE_TAG` and tag it locally | `just pull` |

### Quality & Security

| Recipe | What it does | Example |
| --- | --- | --- |
| `lint` | hadolint on `DOCKERFILE` (picks up `.hadolint.yaml`) | `just lint` |
| `megalint` | MegaLinter on the whole git repo (slow) | `just megalint` |
| `test` | container-structure-test with `tests/test.yml` | `just test` |
| `trivy` / `scan` | vulnerability scan of the image | `just scan` |
| `sbom` | CycloneDX SBOM to `sbom.cdx.json` | `just sbom` |
| `dive` | layer efficiency check in CI mode | `just dive` |
| `history` | layer history | `just history` |
| `size` | image size | `just size` |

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
| `version` | justfile and engine versions | `just version` |
| `req` | checks the engine, its socket, git and curl | `just req` |
| `update-self` | updates this justfile, or the imported one | `just update-self` |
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

## Update and import

`just update-self` downloads the latest release, checks it, compares versions with `sort -V`, and replaces the file only when it is newer. If you import the file from a stub (`import '../justfiles/docker.just'`), the imported file is the one that gets updated. GitHub caches raw files for about 5 minutes.

## Migrating from 1.x

- **Podman first.** Every recipe goes through `CONTAINER_ENGINE`; set it to `docker` to keep the old behavior.
- **Defaults changed:** `IMAGE_NAME` is the directory name instead of `tempimage`, and `REGISTRY` is `docker.io` instead of `hub.docker.com` (which was never a registry host).
- **`lint` is hadolint now.** MegaLinter moved to `megalint`.
- **`dive`** analyzes the image you built instead of rebuilding it.
- **`clean`** actually removes the image tags now, after asking.
- **New:** `build-nc`, `build-multi`, `shell`, `exec`, `login`, `tag`, `sbom`, `history`, `size`, `scan`, compose recipes, `prune`, `version`, `req`.
- **Old clients update fine:** a 1.x `update-self` reads `JUST_VERSION := "2.0.0"` correctly and upgrades.
