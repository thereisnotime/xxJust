# Contributing

Thanks for helping out. xxJust and [xxMake](https://github.com/thereisnotime/xxMake) ship the same recipes under the same names, so most changes touch both repos.

## Adding or changing a recipe

1. Add it to the justfile here **and** to the Makefile in xxMake, with the same name, variables and behavior.
2. Give it a doc comment and a `[group('...')]` attribute (in xxMake: a `## description` on the target line under the right `##@ Section`). Use one of the existing groups.
3. Use `TF_BIN` / `CONTAINER_ENGINE` instead of hardcoding binaries. Third-party tools run in containers; add the image as a `*_IMAGE` variable at the top, pinned to a real tag.
4. Anything that can lose state or data must ask first and respect `CONFIRM=yes`.
5. Update the recipe table (and the diagrams, if the group changes) in the folder's README.
6. Bump `JUST_VERSION` in the file you changed (and `MAKE_VERSION` in xxMake), and add a line to [CHANGELOG.md](CHANGELOG.md).

## Checks

```bash
just --justfile terraform/justfile --fmt --check --unstable
just --justfile docker/justfile --fmt --check --unstable
TF_BIN=terraform tests/smoke-terraform.sh
TF_BIN=tofu tests/smoke-terraform.sh
```

CI runs the same checks plus a docker build/test of `tests/docker`. Use podman for local container runs.

## Commits and pull requests

- Short commit messages in the style of the history: `feat: ...`, `fix: ...`, `docs: ...`, `ci: ...`.
- One topic per pull request, and link the matching xxMake pull request.

By contributing you agree that your work is released under the [MIT License](LICENSE).
