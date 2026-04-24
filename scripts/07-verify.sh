#!/bin/bash
# Verify the full setup: both clusters healthy, Submariner connected,
# Gateway ready, and HTTP traffic working end-to-end.

# Usage: KUBECONFIG_WEST=... KUBECONFIG_EAST=... ./07-verify.sh
set -euo pipefail

: "${KUBECONFIG_WEST:?Set KUBECONFIG_WEST}"
: "${KUBECONFIG_EAST:?Set KUBECONFIG_EAST}"

echo "==> Nodes: cluster-west..."
kubectl --kubeconfig "$KUBECONFIG_WEST" get nodes -o wide

echo ""
echo "==> Nodes: cluster-east..."
kubectl --kubeconfig "$KUBECONFIG_EAST" get nodes -o wide

echo ""
echo "==> Pods: cluster-west (shop)..."
kubectl --kubeconfig "$KUBECONFIG_WEST" get pods -n shop -o wide

echo ""
echo "==> Pods: cluster-east (shop)..."
kubectl --kubeconfig "$KUBECONFIG_EAST" get pods -n shop -o wide

echo ""
echo "==> Submariner status..."
subctl show all --kubeconfig "$KUBECONFIG_WEST"

echo ""
echo "==> ServiceExport (cluster-east)..."
kubectl --kubeconfig "$KUBECONFIG_EAST" get serviceexport -n shop

echo ""
echo "==> ServiceImport (cluster-west — synced by Submariner)..."
kubectl --kubeconfig "$KUBECONFIG_WEST" get serviceimport -n shop

echo ""
echo "==> Gateway status (cluster-west)..."
kubectl --kubeconfig "$KUBECONFIG_WEST" get gateway,httproute -n shop

echo ""
echo "==> Get Gateway external address..."
GW_IP=$(kubectl --kubeconfig "$KUBECONFIG_WEST" \
  get gateway shop-gateway -n shop \
  -o jsonpath='{.status.addresses[0].value}')

if [[ -z "$GW_IP" ]]; then
  echo "Gateway address not assigned yet. Run again in a few seconds."
  exit 1
fi

echo "Gateway IP: $GW_IP"

echo ""
echo "==> Test: store-frontend (cluster-west)..."
curl -s -H "Host: shop.example.com" "http://$GW_IP/" | head -5

echo ""
echo "==> Test: inventory-api (cluster-east, cross-cluster)..."
curl -s -H "Host: shop.example.com" "http://$GW_IP/inventory"
