# devenv

A single, reusable definition of a development environment: one universal
devcontainer image (plus slimmer variants) and the devcontainer template that
projects consume, so that tooling is defined once instead of being copy-pasted
into every repository.

## Layout

| Path                                | Purpose                                                      |
| ----------------------------------- | ------------------------------------------------------------ |
| `image/Dockerfile`                  | The universal image. Every capability is behind a build ARG. |
| `image/scripts/`                    | Install scripts invoked by the Dockerfile.                   |
| `image/variants/`                   | Build-arg presets defining the published tags.               |
| `template/`                         | Files copied into consuming projects.                        |
| `bin/devenv`                        | CLI to build, push and distribute.                           |
| `.github/workflows/build-image.yml` | on-change build of all variants.                             |

## Image variants

Published to `ghcr.io/felixtrautwein/devenv:<variant>`.

| Tag                | Contents                                             |
| ------------------ | ---------------------------------------------------- |
| `web` (= `latest`) | `python` + kubectl, helm, terraform, hcloud, ansible |
| `python`           | python + uv, docker cli, gh                          |
| `embedded`         | `python` + platformio, clang, udev rules             |

Every variant contains the shared base: Debian bookworm with CPython, `uv`,
git + git-lfs, gettext, direnv, zsh, ripgrep, jq, network debugging tools
(`nmap`, `net-tools`, `iputils-ping`), archive tools and `wireguard-tools`,
timezone `Europe/Berlin` and `LANG=C.UTF-8`.

## Usage in a project

```bash
/path/to/devenv/bin/devenv sync /path/to/your-project
```

This writes the shared devcontainer files, workflow support and
`deployment/README.md`. The sealed-secret renderer, deployment README and
`refresh-sealed-secrets.yaml` are updated on every sync. `release.yaml` is
merged up to its repository-specific marker; content below that marker is
preserved. `main.tf` is added only when it does not exist, providing the
Terraform DNS configuration used by the release workflow; content below its
repository-specific marker is preserved. Project-specific files such as
`.devcontainer/Dockerfile`,
`.vscode/settings.json`, `.pre-commit-config.yaml`, `.python-version` and
`pyproject.toml` are preserved or merged as described below. Then reopen the
project in the container.

Sync also seeds a deployment Dockerfile, startup script, root `.dockerignore`
and Kubernetes Namespace, Deployment, Service, Ingress and Kustomization.
These are copy-once examples: existing files are never overwritten, including
image digests updated by the release workflow. Customize them and generate
the cluster-specific SealedSecrets before releasing; see
[the deployment setup checklist](template/deployment/README.md).

Pick a slimmer image by setting `DEVENV_IMAGE` in `.devcontainer/.env`:

```dotenv
DEVENV_IMAGE=ghcr.io/felixtrautwein/devenv:python
```

Project-specific packages go into that project's `.devcontainer/Dockerfile`,
below the marker comment:

```dockerfile
ARG DEVENV_IMAGE=ghcr.io/felixtrautwein/devenv:web
FROM ${DEVENV_IMAGE}

# --- repository specific additions below ---
USER root
RUN apt-get update && apt-get install -y --no-install-recommends libpq-dev \
    && apt-get clean && rm -rf /var/lib/apt/lists/*
USER dev
```

Project-specific setup steps go into an executable
`.devcontainer/postAttachCommand.local.sh`, which the shared post-attach script
runs last.

### USB and serial devices

USB access is opt-in. Enable it when syncing a project, then rebuild its
devcontainer:

```bash
/path/to/devenv/bin/devenv sync --usb /path/to/your-project
```

This adds a Compose override for USB serial (`ttyUSB*` and `ttyACM*`) and raw
USB devices. Later syncs keep both the override and its customizations. The host
initializer detects the `dialout` or `uucp` group; set `HOST_SERIAL_GID` to a
numeric group ID in `.devcontainer/.env` to override it. If the host's group
changes, update or remove that entry and rebuild. Device permissions and udev
rules on the Linux host still apply; raw USB devices may need a different group
or a project-specific rule in the override.

If sync reports that an existing `initializeCommand.sh` has no managed-section
marker, it is left unchanged; set `HOST_SERIAL_GID` manually in that case.

To disable USB access, remove `.devcontainer/docker-compose.usb.yml`, sync
again, and rebuild. Existing containers retain their configuration until rebuilt.

## How the container is wired

- `initializeCommand.sh` runs on the host: it makes sure Docker is available,
  that the user is in the `docker` group, and generates `.devcontainer/.env`
  with `USER`, `WORKSPACE_FOLDER`, `HOST_UID`, `HOST_GID`, `DOCKER_SOCK_GID` and
  `COMPOSE_PROJECT_NAME`. Existing keys such as `DEVENV_IMAGE` are preserved.
- The image ships a fixed user `dev`. `postAttachCommand.sh` remaps its uid/gid
  to the host values and aligns the `docker` group with the host socket gid, so
  the shared image works on any machine while bind mounts stay writable.
- The project is mounted at its host path (`${localWorkspaceFolder}`), so file paths are
  identical inside and outside the container - stack traces, `direnv` whitelists
  and editor jumps all line up. `~/.cache` is a named volume
  (`devenv-cache-$USER`) that also holds the shell history.
- `postAttachCommand.sh` is capability-detecting: it runs `uv sync` only when a
  `pyproject.toml` exists (`--all-packages` for uv workspaces), installs
  pre-commit hooks only when `.pre-commit-config.yaml` exists, enables git-lfs
  only when `.gitattributes` uses it.

## Building locally

```bash
bin/devenv doctor            # check host prerequisites
bin/devenv variants          # list variants
bin/devenv build web         # build locally into the docker daemon
bin/devenv push web python   # build and push to the registry
```

Set `DEVENV_REGISTRY` to publish the images somewhere else.

## Migration notes

`devenv sync` overwrites the managed sealed-secret renderer and deployment
README and refresh workflow. It merges `release.yaml` through its
repository-specific marker and preserves content below it. It also merges
`main.tf` through its Terraform marker and preserves content below it. Existing
`.python-version`, `.pre-commit-config.yaml`, `.vscode/settings.json`,
`.devcontainer/Dockerfile` and `pyproject.toml` are preserved or merged without
replacing repository-specific content. When migrating an existing project,
diff its files against `template/` and keep only the genuinely project-specific
parts.

## Testing template sync

```bash
bash tests/test-sync.sh
bash tests/test-devcontainer.sh
```
