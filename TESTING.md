# Testing Guide

This Helm Chart requires extensive testing to ensure expected behavior are met for everyone.

## Requirements

All tests are run using Docker; no further dependencies are required.

## Test Driven Development

"TDD" practise (Test Driven Development) should be followed when adding a new feature or fixing a bug.

It means that you are expected to:

1. Start by adding a test describing the expected behaviour, that should fails (either because the bug exists in initial state, or because the new feature had not been implemented),
2. Then, change the code according to your intent (fixing a bug, adding a feature or refactoring),
3. Finally, the test suite (including the new test you added earlier) must pass.

## Test Kinds

Please note that this chart has the following kind of tests (see respective sections below for description):

- [Unit Testing](#unit-testing)
- [Static Testing](#static-testing)
- [Release Workflow Testing](#release-workflow-testing)

### Unit Testing

Unit test suite is run by invoking the make target `test`: `make test`.
It is run by default on the CI.

<!-- TODO: Add E2E testing -->

### Static Testing

The static test suite has the following properties:

- Static tests are about linting the YAML files, shell scripts and Helm elements. It is also a set of verifications around versions, names, etc.
- Static tests are fast to run, hence it must be run for each commit and pull requests and are considered blocking when failing.
- Static test suite is run by invoking the make target `lint`: `make lint`. It is run by default on the CI.

The static test suite is implemented with the tool [`ct` (Chart Testing)](https://github.com/helm/chart-testing):

- The Docker image of `ct` is used to ensure all sub-dependencies (helm, kubectl, yamale, etc.) are met for an easier experience for contributor.
- All configuration of `ct` and linters are stored in the directory `lint/`. In particular, the file `lint/ct.yaml` contains
the `ct` configuration.
- Version Increment Check is done against the against the original repository, with the branch `master`. This repository is added as an additional git remote named `traefik` by the make target `lint`. If you wish to temporarly change this behavior, please edit the files `Makefile` and `lint/ct.yaml`.

#### VKS add-on definition

`traefik/vks/addon-config-definition.yaml` is the source of the `addons.kubernetes.vmware.com/addon-config-definition` annotation in `traefik/Chart.yaml`, which VMware vSphere Kubernetes Service reads to install the chart as a Helm add-on. The same source produces `traefik/tests/values/vks-addon-defaults.yaml`, which `traefik/tests/vks-addon_test.yaml` renders.

- `make vks-acd` regenerates both files after a change to the source. `make changelog` runs it too.
- The CI runs `make vks-acd` and fails if it changes either file.
- `make test-vks-acd` checks that the script rewrites an annotation that does not decode or is on more than one line. The CI runs it too.

Both targets need [mikefarah yq](https://github.com/mikefarah/yq) v4 and jq on the host. See [traefik/vks/README.md](traefik/vks/README.md).

### Release Workflow Testing

The release workflow can only be tested by running it. It publishes to the owner of the repository, so it can run on a fork without touching upstream. In the commands below, replace `<you>` with your GitHub user.

#### Setup

1. Fork this repository and enable GitHub Actions on the fork. If the release workflow is disabled, enable it:

    ```bash
    gh workflow enable release.yaml -R <you>/traefik-helm-chart
    ```

2. Create a public repository named `charts`, with a `master` branch that has at least one commit.

3. Turn on GitHub Pages on `charts`, to install the published chart with `helm repo add`:

    ```bash
    gh api -X POST repos/<you>/charts/pages -f 'source[branch]=master' -f 'source[path]=/'
    ```

4. Create a signing key with a passphrase, in a temporary keyring. It must be an RSA key without subkeys:

    ```bash
    export GNUPGHOME=$(mktemp -d)
    gpg --quick-gen-key "Test Traefik-Helm-Chart" rsa4096 sign never
    ```

5. Create two personal access tokens (PAT), with a short expiration. GitHub has no API for this, but the links pre-fill the rights:

    | Secret | Token type | Rights |
    |--------|------------|--------|
    | `CHARTS_TOKEN` | [Fine-grained](https://github.com/settings/personal-access-tokens/new?name=helm-chart-fork-test&expires_in=7&contents=write) | Select only the `charts` repository, with _Contents: Read and write_ |
    | `GHCR_TOKEN` | [Classic](https://github.com/settings/tokens/new?description=helm-chart-fork-test&scopes=write:packages), because ghcr.io does not support fine-grained tokens | `write:packages` |

6. Set the secrets on the fork, in the same shell and one command at a time, then delete the temporary keyring:

    ```bash
    gpg -a --export-secret-keys "Test Traefik-Helm-Chart" | gh secret set GPG_PRIVATE_KEY -R <you>/traefik-helm-chart
    gh secret set GPG_PASSPHRASE -R <you>/traefik-helm-chart
    gh secret set CHARTS_TOKEN -R <you>/traefik-helm-chart
    gh secret set GHCR_TOKEN -R <you>/traefik-helm-chart
    gpgconf --kill all && rm -rf "$GNUPGHOME" && unset GNUPGHOME
    ```

#### Run

1. Push the latest upstream release tag to the fork: the changelog starts from it.
2. On a branch whose name starts with `v`, such as `v-fork-test`, set an unused prerelease `version` in `traefik/Chart.yaml`, such as `43.4.0-fork.1`.
3. Commit and push the branch to the fork. A push starts the workflow only when a `Chart.yaml` changes. To test a workflow fix on the same version, push it and start a new run, because a re-run keeps the old workflow file:

    ```bash
    gh workflow run release.yaml --ref v-fork-test -R <you>/traefik-helm-chart
    ```

`hub-manager` is released too when its current version has no release on the fork. `sync-hub-doc` never runs on a fork.

Check the release and its `traefik.yaml`, the `.tgz` in `charts` and the package on ghcr.io. Then use _Re-run all jobs_: every job must skip its work.

#### Teardown

1. Disable the release workflow, so that a later push to the fork does not publish:

    ```bash
    gh workflow disable release.yaml -R <you>/traefik-helm-chart
    ```

2. Delete each test release with its tag, then the test branch:

    ```bash
    gh release delete v43.4.0-fork.1 --cleanup-tag --yes -R <you>/traefik-helm-chart
    git push <fork-remote> --delete refs/heads/v-fork-test
    ```

3. Delete the secrets:

    ```bash
    for secret in GPG_PRIVATE_KEY GPG_PASSPHRASE CHARTS_TOKEN GHCR_TOKEN; do
      gh secret delete "$secret" -R <you>/traefik-helm-chart
    done
    ```

4. Revoke the [fine-grained](https://github.com/settings/personal-access-tokens) and the [classic](https://github.com/settings/tokens) tokens. Deleting a secret does not revoke its token.

5. Turn off GitHub Pages, and delete the `charts` repository or revert its test commits:

    ```bash
    gh api -X DELETE repos/<you>/charts/pages
    ```

6. Delete the test versions of the `helm/traefik` and `helm/hub-manager` packages, in the _Packages_ tab of your GitHub profile.
