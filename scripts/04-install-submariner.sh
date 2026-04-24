#!/bin/bash
# Run from a machine that has kubeconfig access to BOTH clusters.
# Requires: subctl CLI, KUBECONFIG_WEST and KUBECONFIG_EAST env vars pointing to each cluster's kubeconfig.
#
# Install subctl:
#   curl -Ls https://get.submariner.io | bash
#   export PATH=$PATH:~/.local/bin

# Usage: KUBECONFIG_WEST=... KUBECONFIG_EAST=... ./04-install-submariner.sh
set -euo pipefail

: "${KUBECONFIG_WEST:?Set KUBECONFIG_WEST to the path of cluster-west kubeconfig}"
: "${KUBECONFIG_EAST:?Set KUBECONFIG_EAST to the path of cluster-east kubeconfig}"

echo "==> [1/3] Deploy Submariner broker on cluster-west..."
subctl deploy-broker --kubeconfig "$KUBECONFIG_WEST"

# subctl writes broker-info.subm in the current directory
BROKER_FILE="broker-info.subm"

echo "==> [2/3] Join cluster-west..."
subctl join "$BROKER_FILE" \
  --kubeconfig "$KUBECONFIG_WEST" \
  --clusterid cluster-west \
  --natt=false

echo "==> [3/3] Join cluster-east..."
subctl join "$BROKER_FILE" \
  --kubeconfig "$KUBECONFIG_EAST" \
  --clusterid cluster-east \
  --natt=false

echo "==> Verify connectivity..."
subctl verify --kubeconfig "$KUBECONFIG_WEST" \
  --toconfig "$KUBECONFIG_EAST" \
  --only connectivity \
  --verbose

echo "==> Submariner ready..."
echo "Both clusters are connected. Pod-to-pod traffic crosses cluster boundaries."
