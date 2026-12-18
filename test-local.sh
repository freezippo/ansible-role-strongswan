#!/bin/bash
# Run the molecule scenarios locally.
#
#   ./test-local.sh                      all scenarios on the default images
#   ./test-local.sh default pki          only the named scenarios
#   MOLECULE_IMAGE=centos9 ./test-local.sh default
#
# MOLECULE_IMAGE is a tag of freezippo/ansible-images: debian12, debian13,
# ubuntu-2204, ubuntu-2404, centos9, centos10. Every scenario defaults to
# debian13 except firewall, which defaults to centos9.
#
# site-to-site-xfrm is not part of the default list: it needs XFRM interface
# support in the kernel of the container host, which OrbStack lacks. Run it
# by name against a host that has it (a podman machine, for example, after
# "podman machine ssh sudo modprobe xfrm_interface").

set -u

cd "$(dirname "$0")" || exit 1

ALL_SCENARIOS=(default client custom pki letsencrypt cert-distribution site-to-site firewall source-install)

# The docker modules molecule uses read DOCKER_HOST and ignore the docker CLI
# context, so point them at whatever context is active (Docker Desktop,
# OrbStack, colima, ...).
if [ -z "${DOCKER_HOST:-}" ]; then
    DOCKER_HOST="$(docker context inspect -f '{{.Endpoints.docker.Host}}' 2>/dev/null)"
    export DOCKER_HOST
fi
export PY_COLORS="${PY_COLORS:-1}"
export ANSIBLE_FORCE_COLOR="${ANSIBLE_FORCE_COLOR:-1}"

if ! docker info > /dev/null 2>&1; then
    echo "[ERROR] Docker is not reachable (DOCKER_HOST=${DOCKER_HOST:-unset})." >&2
    exit 1
fi

if ! command -v molecule > /dev/null 2>&1; then
    echo "[ERROR] molecule not found. Install with:" >&2
    echo "        pip install 'ansible-core>=2.21' molecule 'molecule-plugins[docker]' docker" >&2
    exit 1
fi

if [ "$#" -gt 0 ]; then
    SCENARIOS=("$@")
else
    SCENARIOS=("${ALL_SCENARIOS[@]}")
fi

PASSED=()
FAILED=()

for scenario in "${SCENARIOS[@]}"; do
    if [ ! -f "molecule/$scenario/molecule.yml" ]; then
        echo "[ERROR] Unknown scenario: $scenario" >&2
        FAILED+=("$scenario")
        continue
    fi

    echo "========================================"
    echo "Scenario: $scenario"
    echo "========================================"

    # "molecule test" runs the whole sequence (syntax, create, prepare,
    # converge, idempotence, verify, destroy) and fails on any of them,
    # idempotence included.
    if molecule test -s "$scenario"; then
        PASSED+=("$scenario")
    else
        FAILED+=("$scenario")
    fi
done

echo "========================================"
echo "Passed (${#PASSED[@]}): ${PASSED[*]:-none}"
echo "Failed (${#FAILED[@]}): ${FAILED[*]:-none}"

[ "${#FAILED[@]}" -eq 0 ]
