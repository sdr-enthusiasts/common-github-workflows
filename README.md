# sdr-enthusiasts/common-github-workflows

Common GitHub workflows used by sdr-enthusiasts' CI/CD workflows.

- [sdr-enthusiasts/common-github-workflows](#sdr-enthusiastscommon-github-workflows)
  - [Build \& Push Docker Images](#build--push-docker-images)
    - [Example](#example)
    - [Inputs](#inputs)
    - [Building on the next Debian release (`base_variant`)](#building-on-the-next-debian-release-base_variant)
    - [Skipping builds that cannot change the image (`build_ignore_paths`)](#skipping-builds-that-cannot-change-the-image-build_ignore_paths)
    - [Secrets](#secrets)

## Build & Push Docker Images

This action will perform a build & push of docker images.

### Example

```yaml
---
name: ci

on:
  workflow_dispatch:

jobs:
  build_and_push:
    uses: sdr-enthusiasts/common-github-workflows/.github/workflows/sdre.yml@main
    with:
      push_enabled: true
      ghcr_repo_owner: ${{ github.repository_owner }}
      ghcr_repo: ${{ github.repository }}
    secrets:
      ghcr_token: ${{ secrets.GITHUB_TOKEN }}
```

### Inputs

These are the inputs of `sdre.yml`. The older `build_and_push_image.yml` is kept
only in case it is needed again; it takes different inputs, which are described
in that file.

| Input                            | Description                                                                                                                                                                    | Required | Default        |
| -------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------- | -------------- |
| `docker_build_context`           | Path to the docker build context                                                                                                                                               | `false`  | `.`            |
| `docker_build_file`              | Path to the Dockerfile, relative to the repository root                                                                                                                        | `false`  | `./Dockerfile` |
| `push_enabled`                   | Set to `true` to push the image                                                                                                                                                | `false`  | `false`        |
| `push_destinations`              | `;` separated list of push destinations; `ghcr.io` is the only supported value                                                                                                 | `false`  | `ghcr.io`      |
| `ghcr_repo_owner`                | The GitHub user or organisation the image is pushed to; also the ghcr.io login name                                                                                            | `true`   |                |
| `ghcr_repo`                      | The ghcr.io repository the image is pushed to, as `owner/name`                                                                                                                 | `true`   |                |
| `platform_linux_arm32v7_enabled` | Set to `true` to build for `linux/arm/v7`                                                                                                                                      | `false`  | `true`         |
| `platform_linux_arm64v8_enabled` | Set to `true` to build for `linux/arm64`                                                                                                                                       | `false`  | `true`         |
| `platform_linux_amd64_enabled`   | Set to `true` to build for `linux/amd64`                                                                                                                                       | `false`  | `true`         |
| `build_latest`                   | Set to `true` to publish the `docker_latest_tag` tag, plus `<tag>-build-<run number>`                                                                                          | `false`  | `true`         |
| `build_baseimage_test`           | Set to `true` to publish a `baseimage-test` tag, built after applying `build_baseimage_url`                                                                                    | `false`  | `false`        |
| `build_baseimage_url`            | Not a URL: the `PATTERN/REPLACEMENT` of a sed substitution that redirects `FROM`, e.g. `:base/:base-test-pr`. Required when `build_baseimage_test` is `true`, otherwise unused | `false`  |                |
| `dockerfile_changes`             | The `PATTERN/REPLACEMENT` of a sed substitution applied to the Dockerfile before building                                                                                      | `false`  |                |
| `docker_latest_tag`              | The tag `build_latest` publishes                                                                                                                                               | `false`  | `latest`       |
| `base_variant`                   | Debian codename to build on; see [below](#building-on-the-next-debian-release-base_variant)                                                                                    | `false`  |                |
| `base_variant_exclude`           | SDR-E images `base_variant` leaves as written, comma or space separated                                                                                                        | `false`  |                |
| `build_ignore_paths`             | See [below](#skipping-builds-that-cannot-change-the-image-build_ignore_paths)                                                                                                  | `false`  |                |
| `verify_s6_enabled`              | Check the image's s6 services after building; see [the action](.github/actions/verify-s6-services/README.md)                                                                   | `false`  | `true`         |
| `verify_s6_runtime_platform`     | Platform on which the check also starts the container, or `all`; the others are only inspected                                                                                 | `false`  | `linux/amd64`  |
| `verify_s6_container_env`        | Newline-separated `KEY=VALUE` pairs to pass to that container                                                                                                                  | `false`  |                |
| `verify_s6_http_probe`           | URL that must answer from inside that container                                                                                                                                | `false`  |                |
| `verify_s6_strict_startup`       | Set to `true` to fail when a service is not up, even if it was given no credentials                                                                                            | `false`  | `false`        |
| `armv7_force_emulation`          | Testing only: build `linux/arm/v7` under QEMU even on a host that runs it natively                                                                                             | `false`  | `false`        |

### Building on the next Debian release (`base_variant`)

`sdre.yml` can build an image on the next Debian release's base images while the
stable build carries on unchanged. Leave `base_variant` blank (the default) for
the normal stable build; set it to the next release's codename for the next
build:

```yaml
build_and_push_next:
  uses: sdr-enthusiasts/common-github-workflows/.github/workflows/sdre.yml@<sha>
  with:
    push_enabled: true
    ghcr_repo_owner: ${{ github.repository_owner }}
    ghcr_repo: ${{ github.repository }}
    base_variant: forky
  secrets:
    ghcr_token: ${{ secrets.GITHUB_TOKEN }}
```

With `base_variant: forky`:

| Reference in the Dockerfile               | Built from                                      |
| ----------------------------------------- | ----------------------------------------------- |
| `ghcr.io/sdr-enthusiasts/docker-baseimage:<tag>` | `ghcr.io/sdr-enthusiasts/docker-baseimage:forky-<tag>` |
| `ghcr.io/sdr-enthusiasts/<image>:latest`  | `ghcr.io/sdr-enthusiasts/<image>:next`          |
| `ghcr.io/sdr-enthusiasts/<image>:<tag>`   | `ghcr.io/sdr-enthusiasts/<image>:next-<tag>`    |

The image itself is published as `:next` instead of `:latest`, or `:next-<tag>`
when `docker_latest_tag` is something else, plus the usual `-build-N` tag.

- The Dockerfile is read as whole instructions (continuation lines joined), and
  only images an instruction consumes are rewritten: `FROM`'s image,
  `COPY --from=` and `RUN --mount=...,from=`, for `ghcr.io/sdr-enthusiasts`
  images. Comments, `LABEL`s, command text and heredoc bodies are never touched.
- The rewrite runs after `dockerfile_changes` and `build_baseimage_url`, so it
  composes with both.
- The build fails if any rewritten image is not published, if a reference is
  pinned by digest, or if a `FROM`/`--from` uses a build argument (e.g.
  `FROM $BASE`), so a next build never quietly builds on a stable image.
- `base_variant_exclude` lists SDR-E images that do not depend on the Debian
  release and must be left as written, e.g. `base_variant_exclude: acars-bridge`.

The rules live in `.github/actions/apply-base-variant/apply-base-variant.sh`;
`test_fixtures/run-base-variant-selftest.sh` tests them.

### Skipping builds that cannot change the image (`build_ignore_paths`)

By default every pull request builds the image on every enabled platform, even
one that only updates `flake.lock`. `build_ignore_paths` lists the files that
cannot affect the image. When every file a pull request changes is on the list,
the build is skipped and the call still succeeds:

```yaml
test_build:
  uses: sdr-enthusiasts/common-github-workflows/.github/workflows/sdre.yml@<sha>
  with:
    ghcr_repo_owner: ${{ github.repository_owner }}
    ghcr_repo: ${{ github.repository }}
    build_ignore_paths: |
      flake.lock
      flake.nix
      **/*.md
  secrets:
    ghcr_token: ${{ secrets.GITHUB_TOKEN }}
```

Before listing a file, check that the Dockerfile never reads it. `COPY . .` and
`--mount=type=bind,source=./` expose the whole repository to the build, so look
at what the commands use from it.

- Patterns are case-sensitive and relative to the repository root. `*` stays
  within one directory, so `*.md` is the root only and `**/*.md` is any depth.
  `docs` and `docs/**` both cover the whole directory. Lines starting with `#`
  are comments.
- A leading `!`, `/` or `:`, a `.` or `..` path component (`./README.md`), and
  `**` inside a name (`**.md`), are errors.
- The whole pull request is compared with its base, so an ignored commit on top
  of a code change still builds. Deleted files count as changed, and a rename
  counts as both its old and its new path.
- These always build: any event other than `pull_request`, a build that pushes,
  and a change to the Dockerfile being built, any `.dockerignore` or the workflow
  that started the run. If that workflow reaches `sdre.yml` through another
  reusable workflow, do not ignore the one in between: it is not recognised.

Do not put `paths` or `paths-ignore` on the calling workflow instead. A workflow
filtered out that way never reports, so a required check on it stays pending and
blocks the merge. Require a job that runs with `if: always()` and checks this
call's result, not one of the build jobs: a skipped build job reports under a
different name.

The rules live in `.github/actions/check-build-needed/check-build-needed.sh`;
`test_fixtures/run-build-needed-selftest.sh` tests them.

### Secrets

| Secret       | Description                                                              |
| ------------ | ------------------------------------------------------------------------ |
| `ghcr_token` | GitHub token for ghcr.io. The build logs in with it even without pushing |
