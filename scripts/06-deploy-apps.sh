#!/bin/bash
# Deploy workloads on both clusters and apply Gateway/HTTPRoute on cluster-west.
# Run from a machine with access to both kubeconfigs.

# Usage: KUBECONFIG_WEST=... KUBECONFIG_EAST=... ./06-deploy-apps.sh
set -euo pipefail

: "${KUBECONFIG_WEST:?Set KUBECONFIG_WEST}"
: "${KUBECONFIG_EAST:?Set KUBECONFIG_EAST}"

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo "==> [1/5] Create namespaces..."
kubectl --kubeconfig "$KUBECONFIG_WEST" apply -f "$REPO_ROOT/manifests/cluster-west/namespace.yaml"
kubectl --kubeconfig "$KUBECONFIG_EAST" apply -f "$REPO_ROOT/manifests/cluster-east/namespace.yaml"

echo "==> [2/5] Deploy store-frontend on cluster-west..."
kubectl --kubeconfig "$KUBECONFIG_WEST" apply -f "$REPO_ROOT/manifests/cluster-west/apps/store-frontend.yaml"

echo "==> [3/5] Deploy inventory-api on cluster-east..."
kubectl --kubeconfig "$KUBECONFIG_EAST" apply -f "$REPO_ROOT/manifests/cluster-east/apps/inventory-api.yaml"

echo "==> [4/5] Export inventory-api from cluster-east via Submariner..."
kubectl --kubeconfig "$KUBECONFIG_EAST" apply -f "$REPO_ROOT/manifests/cluster-east/submariner/service-export.yaml"

echo "==> Wait — Submariner syncs ServiceImport to cluster-west (~10s)..."
sleep 12
echo "ServiceImport on cluster-west:"
kubectl --kubeconfig "$KUBECONFIG_WEST" get serviceimport -n shop 2>/dev/null || echo "(not yet visible — wait a few more seconds)"

echo "==> [5/5] Apply GatewayClass, Gateway, and HTTPRoutes on cluster-west..."
kubectl --kubeconfig "$KUBECONFIG_WEST" apply -f "$REPO_ROOT/manifests/cluster-west/gateway/gatewayclass.yaml"
kubectl --kubeconfig "$KUBECONFIG_WEST" apply -f "$REPO_ROOT/manifests/cluster-west/gateway/gateway.yaml"
kubectl --kubeconfig "$KUBECONFIG_WEST" apply -f "$REPO_ROOT/manifests/cluster-west/gateway/httproute-local.yaml"
kubectl --kubeconfig "$KUBECONFIG_WEST" apply -f "$REPO_ROOT/manifests/cluster-west/gateway/httproute-cross-cluster.yaml"

echo ""
echo "==> Done...."
echo "Wait ~30s for the Envoy Gateway LoadBalancer to get an address, then run:"
echo "  kubectl --kubeconfig \$KUBECONFIG_WEST get gateway -n shop shop-gateway"
