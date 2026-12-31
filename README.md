# sdr-enthusiasts/common-github-workflows

Common GitHub workflows used by sdr-enthusiasts' CI/CD workflows.

- [sdr-enthusiasts/common-github-workflows](#sdr-enthusiastscommon-github-workflows)
  - [Build \& Push Docker Images](#build--push-docker-images)
    - [Example](#example)
    - [Inputs](#inputs)
      - [`get_version_method`](#get_version_method)
        - [Method: `cargo_toml_file_in_image`](#method-cargo_toml_file_in_image)
        - [Method: `cargo_toml_file_in_repo`](#method-cargo_toml_file_in_repo)
        - [Method: `file_in_container`](#method-file_in_container)
        - [Method: `git_commit_hash_short`](#method-git_commit_hash_short)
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

| Input                            | Description                                                                                                | Required | Default                                 |
| -------------------------------- | ---------------------------------------------------------------------------------------------------------- | -------- | --------------------------------------- |
| `docker_build_context`           | Path to docker build context                                                                               | `false`  | `.`                                     |
| `docker_build_file`              | Path to the dockerfile within `docker_build_context`                                                       | `false`  | `./Dockerfile`                          |
| `push_enabled`                   | Set to `true` to push the image                                                                            | `false`  | `false`                                 |
| `push_destinations`              | Expects `;` separated list containing one or more of `ghcr.io`, `dockerhub`                                | `false`  | `ghcr.io`                               |
| `dockerhub_profile`              | The dockerhub username/profile/organisation the image should be pushed to                                  | `false`  |                                         |
| `dockerhub_username`             | The dockerhub username (if different to `dockerhub_profile`). If not given, reverts to `dockerhub_profile` |          |                                         |
| `dockerhub_repo`                 | The dockerhub repository the image should be pushed to                                                     | `false`  |                                         |
| `ghcr_repo_owner`                | The github username/profile/organisation the repo to be pushed to belongs to                               | `false`  |                                         |
| `ghcr_repo`                      | The ghcr.io repository the image should be pushed to                                                       | `false`  |                                         |
| `platform_linux_arm32v6_enabled` | Set to true to build for the `linux/arm/v6` platform                                                       | `false`  | `false`                                 |
| `platform_linux_arm32v7_enabled` | Set to true to build for the `linux/arm/v7` platform                                                       | `false`  | `true`                                  |
| `platform_linux_arm64v8_enabled` | Set to true to build for the `linux/arm64` platform                                                        | `false`  | `true`                                  |
| `platform_linux_amd64_enabled`   | Set to true to build for the `linux/amd64` platform                                                        | `false`  | `true`                                  |
| `platform_linux_i386_enabled`    | Set to true to build for the `linux/i386` platform                                                         | `false`  | `false`                                 |
| `build_enabled`                  | Set to `true` to build images                                                                              | `false`  | `true`                                  |
| `build_platform_specific`        | Set to `true` to also build platform specific images                                                       | `false`  | `true`                                  |
| `build_latest`                   | Set to `true` to include a latest tag                                                                      | `false`  | `true`                                  |
| `build_test`                     | Set to `true` to include a test tag                                                                        | `false`  | `false`                                 |
| `build_version_specific`         | Set to `true` to include a version tag                                                                     | `false`  | `true`                                  |
| `get_version_method`             | See below                                                                                                  | `false`  | `file_in_container:file=/IMAGE_VERSION` |
| `build_nohealthcheck`            | Set to true to build a nohealthcheck version                                                               | `false`  | `true`                                  |
| `build_with_tmpfs`               | Set to true to use [`docker-on-tmpfs`](https://github.com/marketplace/actions/docker-on-tmpfs)             | `false`  | `false`                                 |
| `cache_enabled`                  | Utilise the [GitHub action cache](https://github.com/marketplace/actions/cache)                            | `false`  | `false`                                 |
| `cache_path`                     | Should match the `path:` input to the `actions/cache` step in a previous job                               | `false`  |                                         |
| `cache_key`                      | Should match the `key:` input to the `actions/cache` step in a previous job                                | `false`  |                                         |

#### `get_version_method`

The syntax is `method[:argument=value]`

##### Method: `cargo_toml_file_in_image`

Takes argument `file`, pointing to a `Cargo.toml` file inside the image. This file does not need to exist in the image before it is built (ie: it can be generated during the build process).

Example:

```yaml
build_and_push:
  uses: sdr-enthusiasts/common-github-workflows/.github/workflows/sdre.yml@main
  with:
    get_version_method: cargo_toml_file_in_image:file=/Cargo.toml
```

The syntax above will read the version from the `version =` directive, inside the `[package]` section of `/Cargo.toml` after the image is built.

##### Method: `cargo_toml_file_in_repo`

Takes argument `file`, pointing to a `Cargo.toml` file inside the repo.

Example:

```yaml
build_and_push:
  uses: sdr-enthusiasts/common-github-workflows/.github/workflows/sdre.yml@main
  with:
    get_version_method: cargo_toml_file_in_repo:file=/Cargo.toml
```

The syntax above will read the version from the `version =` directive, inside the `[package]` section of `/Cargo.toml` in the repo.

##### Method: `file_in_container`

Takes argument `file`, pointing to a file inside the image. This file does not need to exist in the image before it is built (ie: it can be generated during the build process).

Example:

```yaml
build_and_push:
  uses: sdr-enthusiasts/common-github-workflows/.github/workflows/sdre.yml@main
  with:
    get_version_method: file_in_container:file=/IMAGE_VERSION
```

The syntax above will read the contents of the file `/IMAGE_VERSION` after the image is built.

##### Method: `git_commit_hash_short`

Takes no arguments. Will use the first 7 characters from the git commit hash. This is retrieved by running `git rev-parse HEAD` on the checked-out repository.

Example:

```yaml
build_and_push:
  uses: sdr-enthusiasts/common-github-workflows/.github/workflows/sdre.yml@main
  with:
    get_version_method: git_commit_hash_short
```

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

| Input             | Description                                                             |
| ----------------- | ----------------------------------------------------------------------- |
| `dockerhub_token` | If pushing to dockerhub, this should be a token for `dockerhub_profile` |
| `ghcr_token`      | If pushing to ghcr.io, this should be a github token                    |
