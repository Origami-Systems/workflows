# Origami Systems Workflows

Reusable GitHub Actions workflows for Origami Systems applications and services. Callers must grant the permissions listed below; a reusable workflow cannot increase the permissions granted by its caller.

Existing callers use `@main`. For predictable releases, callers should pin this repository to a reviewed commit SHA. Publish a new major tag before making breaking changes, document its migration, and move callers deliberately. The current defaults remain compatible with existing callers; in particular, image builds push by default.

## Nuxt

`nuxt-check.yml` installs dependencies, prepares Nuxt, and runs `vp check`. It requires `contents: read` and `packages: read`. `runner` defaults to `ubuntu-latest`; `working-directory` defaults to `.`. Vite+ resolves Node.js from the project. The working directory is also where setup detects the lockfile and installs dependencies. For workspaces that must install at the root, use the root directory and run project-specific checks in the caller.

```yaml
jobs:
  check:
    permissions:
      contents: read
      packages: read
    uses: Origami-Systems/workflows/.github/workflows/nuxt-check.yml@main
    with:
      working-directory: .
```

`nuxt-build.yml` builds a Docker image and optionally pushes to GHCR. It requires `contents: read` and `packages: write`, including when `push` is false under the current permission contract. The caller's `GITHUB_TOKEN` needs access to any private packages used during the Docker build. `SENTRY_AUTH_TOKEN` is optional and passed as a BuildKit secret. Inputs: required `image`; `tag` defaults to `latest`; `push` defaults to `true`; `dockerfile` defaults to `Dockerfile.production`; `context` defaults to `.`; `platforms` defaults to `linux/amd64`; and `runner` defaults to `ubuntu-latest`. It tags the image with both `tag` and the commit SHA. It passes the Docker `ENV` build argument as `staging` when the `dockerfile` name ends in `.staging`, and `production` otherwise.

```yaml
jobs:
  build:
    permissions:
      contents: read
      packages: write
    uses: Origami-Systems/workflows/.github/workflows/nuxt-build.yml@main
    with:
      image: example-app
      push: false
      tag: test
```

For a release, explicitly set `push: true` and the intended `tag`. Restrict the caller's release trigger to trusted branches or tags. For pull request builds, select an explicit PR tag if pushing is required, or set `push: false`.

## Go

`go-lint.yml` runs golangci-lint and needs `contents: read`. `go-build.yml` builds a container and requires `contents: read` and `packages: write`, even for `push: false` under the current contract. Both require the caller's `CI_APP_PRIVATE_KEY` secret and `CI_APP_CLIENT_ID` variable for a GitHub App installed with read access to `stack`. The build passes its App token to Docker as the `github_token` and `ORIGAMI_SYSTEMS_GO_PACKAGES` BuildKit secrets. Dockerfiles can consume either name and must not copy the token into an image layer.

```yaml
jobs:
  lint:
    permissions:
      contents: read
    uses: Origami-Systems/workflows/.github/workflows/go-lint.yml@main
    secrets:
      CI_APP_PRIVATE_KEY: ${{ secrets.CI_APP_PRIVATE_KEY }}
  build:
    permissions:
      contents: read
      packages: write
    uses: Origami-Systems/workflows/.github/workflows/go-build.yml@main
    with:
      image: example-service
      push: false
      publish-latest: false
    secrets:
      CI_APP_PRIVATE_KEY: ${{ secrets.CI_APP_PRIVATE_KEY }}
```

Go lint inputs are `go-version` (default `1.27.3`), `lint-version` (default `v2.15.0`), `runner` (default `ubuntu-24.04`), and `working-directory` (default `.`). Go build requires an `image` and a root `VERSION` file. Its other inputs are `tag` (default empty), `platforms` (default `linux/amd64,linux/arm64`), `dockerfile` (default `Dockerfile.production`), `context` (default `.`), `push` (default `true`), and `publish-latest` (default `true`). When `tag` is set, the image uses that tag and the commit SHA. Otherwise it uses `VERSION` and the commit SHA, plus `latest` when `publish-latest` is true. For pull requests, pass `tag: ${{ format('pr-{0}', github.event.pull_request.number) }}` to avoid overwriting release tags. Choose release triggers carefully because version and latest tags can be overwritten.

## Astro

`astro-check.yml` installs with Vite+ and runs a build command. It requires `contents: read` and `packages: read`. Inputs are `runner` (default `ubuntu-latest`), `node-version` (default `26.15.1`), `working-directory` (default `.`), and `build-command` (default `vp run build`). The setup action installs and detects the lockfile in `working-directory`.

```yaml
jobs:
  check:
    permissions:
      contents: read
      packages: read
    uses: Origami-Systems/workflows/.github/workflows/astro-check.yml@main
```

`astro-build.yml` builds with the Astro action and deploys to GitHub Pages by default. It requires `contents: read`, `packages: read`, `pages: write`, and `id-token: write`; configure the caller repository's Pages source to use GitHub Actions. Inputs are `runner`, `node-version`, `package-manager` (default `pnpm@12.30.1`), `build-command` (default `pnpm run build`), `path` (default `.`), and `deploy` (default `true`).

```yaml
jobs:
  pages:
    permissions:
      contents: read
      packages: read
      pages: write
      id-token: write
    uses: Origami-Systems/workflows/.github/workflows/astro-build.yml@main
    with:
      deploy: true
```

## Shared images

`images.yml` builds four base images for `linux/amd64` and `linux/arm64` and publishes them to `ghcr.io/origami-systems`.

| Image | Version tag | Contents |
| --- | --- | --- |
| `go-builder` | `1.27` | Go on Alpine with git, `GOPRIVATE` set for this organization, and `CGO_ENABLED=0` |
| `go-runtime` | `1` | `scratch` with CA certificates, running as UID 65532 |
| `node-builder` | `26` | Node.js on Debian slim with git and pnpm |
| `node-runtime` | `26` | Node.js on Debian slim with `NODE_ENV=production`, running as `node`. Sets `NUXT_PUBLIC_ENVIRONMENT` in the app's image from the `ENV` build argument (default `production`) |

The workflow publishes when `images/` or the workflow changes on `main`, and rebuilds every Sunday to pick up base image and package updates. Pull requests build the images without publishing them.

Each build moves `latest` and the version tag. It also publishes a dated tag such as `1.27-20261218`, which a second build on the same day overwrites. Builds from a push add a `sha-<commit>` tag. Pin the image digest if the base must never change.

```dockerfile
FROM --platform=$BUILDPLATFORM ghcr.io/origami-systems/go-builder:1.27 AS builder
ARG TARGETOS TARGETARCH
COPY . .
RUN GOOS=$TARGETOS GOARCH=$TARGETARCH go build -trimpath -o /server ./cmd/main/

FROM ghcr.io/origami-systems/go-runtime:1
COPY --from=builder /server /server
ENTRYPOINT ["/server"]
```

`go-runtime` has no time zone data, so import `time/tzdata` in services that call `time.LoadLocation`. It runs as a non-root user. Docker allows that user to bind port 80, but some other container runtimes do not.

Dependabot updates Node.js within its major version. For a new Node.js major or Go minor version, change the Dockerfile and the version in the `images.yml` matrix together. Update `PNPM_VERSION` by hand.

## Maintenance

Dependabot maintains GitHub Actions dependencies. Readable action references are pinned to commits in `.github/workflows/actions.lock`, including dependencies used by composite actions. Review lockfile changes, including commit and repository identity changes, with each dependency update. The actionlint version in `lint.yml` is pinned separately and needs manual updates.

Install GitHub's extension with `gh extension install github/gh-actions-lock`, then run `gh actions-lock --no-narrow` whenever workflows gain or lose action dependencies. Run `gh actions-lock --verify-local` for an offline coverage check or `gh actions-lock --verify` to check the pins against GitHub. Dependabot updates the lockfile alongside action version updates for onboarded workflows. Reusable workflow calls are not pinned by this lockfile; external callers should pin their reusable workflow references separately.

The integration workflow calls the frontend checks against fixtures, including a nested Nuxt project. It does not exercise private package access, Docker publishing, or Pages deployment. Test those paths in an appropriate caller before releasing related changes. Changes to the working directory or default publishing behavior need a caller audit and a documented migration. A future major version can make image publishing and mutable tags explicit after callers have opted in.

## Combined app repositories

The `app-go-lint.yml` and `app-go-build.yml` workflows target a Go module in `backend/`. The build reads `backend/VERSION`, uses `backend` as its Docker context, and defaults to `dockerfiles/backend.Dockerfile`. The `app-nuxt-check.yml` workflow installs from the repository root and runs Nuxt preparation and checks in `frontend/`; `app-nuxt-build.yml` uses the root Docker context and `dockerfiles/frontend.Dockerfile`. The build workflows accept an `environment` input (default `production`) and pass it as the Docker `ENV` build argument. Their remaining permissions, secrets and image inputs match the Go and Nuxt workflows above.

`app-nuxt-workspace-check.yml` installs at the repository root and runs `vp check`, `vp test`, and `vp run -r typecheck` for workspace packages with a typecheck script. It requires `contents: read` and `packages: read`. Set `run-tests` or `run-typechecks` to `false` if a workspace does not provide those checks. `runner` defaults to `ubuntu-latest`. Package installation must prepare any generated types needed by the checks.

```yaml
jobs:
  workspace:
    permissions:
      contents: read
      packages: read
    uses: Origami-Systems/workflows/.github/workflows/app-nuxt-workspace-check.yml@main
```

Reusable workflows cannot filter the caller's events. Add `paths` filters to each app's pull request and push callers, including shared workspace files used by the frontend. See the Signups repository's `.github/workflows/app-*-*.yml` for an example. Publish these reusable workflows before enabling callers that reference `@main`.
