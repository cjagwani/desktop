# Contributing to the OpenShell desktop drivers

## Setup

Install the Rust toolchain pinned in `rust-toolchain.toml` (rustup installs it on first use) and
[mise](https://mise.jdx.dev/) for the lint tools:

```shell
mise install --locked
```

The VM driver's tests build ext4 images and need `mke2fs` (e2fsprogs 1.43 or newer), for example
from `nix shell nixpkgs#e2fsprogs` or your package manager.

`mise tasks` lists every task. The ones you need most:

| Task | What it does |
|------|--------------|
| `mise run ci` | Everything the `ci` job runs: format check, clippy, tests |
| `mise run fmt` | Format the code |
| `mise run workflows:check` | Lint the GitHub workflows and the `hack/` scripts |
| `mise run openshell:bump -- <sha>` | Move the OpenShell pin (see OpenShell versions) |

## Commits and pull requests

- Use [Conventional Commits](https://www.conventionalcommits.org/):
  `<type>(<scope>): <description>`.
- Sign off every commit (`git commit --signoff`) for the [Developer Certificate
  of Origin](https://developercertificate.org/).
- Every change goes through a pull request with an approval from a code owner
  who did not push last.

## OpenShell versions

The drivers build against OpenShell's platform crates (`openshell-core`, `openshell-driver-sdk`,
`openshell-driver-launch` and others) at one `ai-openshell/openshell` commit. It is the `rev` of the
OpenShell git dependencies, which must be a full commit SHA, in:

- the root `Cargo.toml`, and its `Cargo.lock`;
- every `Cargo.toml` under `tests/` (the workspace roots and members such as
  `tests/suites/drivers/podman/userns`) and the `Cargo.lock` of each test workspace
  (`tests/suites/drivers/*` and `tests/testkit`);
- the flake's `openshell` input (the tmachine library) in `flake.nix`, and its `flake.lock`.

Nothing else holds the commit. The Driver Build and Test workflow reads it with
`hack/openshell-rev.sh` and uses it for OpenShell's published test-inputs bundle
(`ghcr.io/ai-openshell/openshell/test-inputs:<sha>`), which holds the gateway and the conformance
suite. The `OpenShell pins` check in `ci.yml` fails unless every manifest and lockfile names the
same commit. `mise run openshell:rev` prints it.

To update it, pick a commit of OpenShell's main, preferably a release tag's, that has a published
test-inputs bundle (if there is none, ask for one in OpenShell). Then run the **OpenShell Pin
Bump** workflow with its full SHA, which opens the pull request, or locally run
`mise run openshell:bump -- <sha>` (it needs `nix` for the flake's lock) and `mise run ci` and
open it yourself. Reading the bundle needs
`read:packages` (`GHCR_TOKEN`, or your `gh` login); the script exits 3 when there is no bundle and 4
when the token can't read it.

Setup of the workflow, once, by a repository admin:

1. A GitHub App owned by `ai-openshell`, without a webhook, with the repository permissions
   Contents and Pull requests (read and write) only, installed on this repository only.
2. The environment `openshell-bump`, deployable from `main` only, with the App's client ID and
   private key as the secrets `OPENSHELL_BUMP_CLIENT_ID` and `OPENSHELL_BUMP_PRIVATE_KEY`.
3. Read access to the test-inputs package: the package grants this repository access, or the
   `OPENSHELL_ARTIFACTS_TOKEN` secret has `read:packages`.
4. A first run with `dry-run` checked.

A manual run of Driver Build and Test can override the commit (`openshell-rev`) and the bundle
(`openshell-test-inputs`) to try another gateway, tmachine library and test runner without moving
the pin: `hack/lock-openshell-input.sh` locks the flake's `openshell` input to that commit for the
run. The override doesn't reach the suites, which still build against the testkit at the pinned
commit; to test them against another commit, move the pin.

## tmachine environments

The suites run in tmachine VMs. `tests/tmachine/default.nix` defines every environment
`tests/suites/ci-matrix.yaml` names, and the `tmachine` and `openshell-test-runner` wrappers, with
OpenShell's tmachine library (`openshell.lib.<system>.tmachine`; see "Using tmachine from another
repository" in OpenShell's `tests/tmachine/README.md`). The bases (Ubuntu with Docker, Fedora with
rootful or rootless Podman), the installers (`binaries`, `none`) and the testsuites stay in
OpenShell; the features this repository's environments add are under `tests/tmachine/features`,
copied from OpenShell's. The flake exposes the environments as `legacyPackages.<system>.tmachine-envs`.

Each environment is built exactly as OpenShell builds the one of the same name, so its derivation is
OpenShell's and its layers come from OpenShell's Cachix; only the disk is assembled locally. Keep it
that way: check a change with

```shell
nix eval --raw .#tmachine-envs.<environment>.drvPath
nix eval --raw github:ai-openshell/openshell/$(hack/openshell-rev.sh)#tmachine-envs.<environment>.drvPath
```

To run a suite locally, stage the inputs under `artifacts/` (or point `TMACHINE_ARTIFACTS` at them)
as `prepare-inputs` in `driver-build-test.yml` does, then for example:

```shell
nix run .#tmachine -- test ubuntu-docker-rootful-additional-ca none boot
nix run .#openshell-test-runner -- run --matrix tests/suites/ci-matrix.yaml \
  --suite drivers/docker --environment ubuntu-docker-rootful-additional-ca --installer binaries
```

## History

The drivers were imported from `ai-openshell/openshell` with their history. `hack/migration/FREEZE`
records the commit, and `hack/migration/` has the scripts that extracted and verified it.
