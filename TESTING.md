# Testing Guide

This Helm Chart requires extensive testing to ensure expected behavior are met for everyone.

## Requirements

- `make test`: [Helm](https://helm.sh/docs/intro/install/) and the [helm-unittest](https://github.com/helm-unittest/helm-unittest) plugin
- `make lint`: Docker
- `make docs`, `make schema`, `make changelog` and the VKS targets: [mise](https://mise.jdx.dev), which installs the tools pinned in `mise.toml`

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

See [traefik/vks/README.md](traefik/vks/README.md).
