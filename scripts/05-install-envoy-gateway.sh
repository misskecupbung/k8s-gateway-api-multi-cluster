#!/bin/bash
# Run on cluster-west (or from any machine with KUBECONFIG set to cluster-west).
# Installs Gateway API CRDs and Envoy Gateway v1.2.

# Usage: ./05-install-envoy-gateway.sh
set -euo pipefail

ENVOY_GW_VERSION="v1.2.6"

echo "==> [1/2] Install Gateway API CRDs (standard channel)..."
kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.2.1/standard-install.yaml

echo "==> [2/2] Install Envoy Gateway..."
helm install eg \
  oci://docker.io/envoyproxy/gateway-helm \
  --version "$ENVOY_GW_VERSION" \
  --namespace envoy-gateway-system \
  --create-namespace

echo "==> Wait for Envoy Gateway to be ready..."
kubectl rollout status deployment/envoy-gateway \
  -n envoy-gateway-system \
  --timeout=120s

echo "==> Envoy Gateway ready..."
kubectl get pods -n envoy-gateway-system
