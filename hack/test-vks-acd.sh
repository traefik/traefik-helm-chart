#!/bin/bash

# Tests for hack/vks-acd.sh: it rewrites the annotation in traefik/Chart.yaml
# when the annotation does not decode or is on more than one line. Each case
# corrupts a copy of Chart.yaml, runs the script on the copy, and expects one
# annotation line that decodes to the same definition as an uncorrupted copy.

set -uo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
key="addons.kubernetes.vmware.com/addon-config-definition"
workdir="$(mktemp -d)"
trap 'rm -rf "${workdir}"' EXIT
failed=0

# generate <name> <awk program applied to Chart.yaml; prefix is the annotation line start>
# Prints the definition that the script leaves in the copy, if it is on one line and decodes.
generate() {
  local dir="${workdir}/$1"
  for f in hack/vks-acd.sh traefik/Chart.yaml traefik/vks/addon-config-definition.yaml traefik/tests/values/vks-addon-defaults.yaml; do
    mkdir -p "${dir}/$(dirname "${f}")" && cp "${root}/${f}" "${dir}/${f}"
  done
  awk -v prefix="  ${key}: " "$2" "${root}/traefik/Chart.yaml" >"${dir}/traefik/Chart.yaml"
  "${dir}/hack/vks-acd.sh" &&
    [ "$(grep -c "^  ${key}:" "${dir}/traefik/Chart.yaml")" = 1 ] &&
    yq ".annotations[\"${key}\"]" "${dir}/traefik/Chart.yaml" | base64 -d | gzip -d -c 2>/dev/null | yq -o=json '.' | jq -cS .
}

if ! expected="$(generate reference '{ print }')"; then
  echo "Error: hack/vks-acd.sh fails on an unchanged copy"
  exit 1
fi

# run_case <name> <awk program>
run_case() {
  local actual
  if actual="$(generate "$1" "$2")" && [ "${actual}" = "${expected}" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1"
    failed=1
  fi
}

# Without its last bytes, the gzip stream loses its checksum, which VKS rejects.
# shellcheck disable=SC2016 # $0 is awk's.
run_case truncated 'index($0, prefix) == 1 { $0 = substr($0, 1, length($0) - 10) } { print }'
# A merge can keep two versions of the line.
# shellcheck disable=SC2016 # $0 is awk's.
run_case duplicated 'index($0, prefix) == 1 { print } { print }'

if [ "${failed}" = 1 ]; then
  exit 1
fi
echo "VKS add-on generator tests OK"
