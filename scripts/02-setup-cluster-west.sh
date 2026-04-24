#!/bin/bash
# Run on the cluster-west control-plane node only.
# Pod CIDR must not overlap with cluster-east (10.245.0.0/16).

set -euo pipefail

CONTROL_PLANE_IP="${1:?Usage: $0 <control-plane-ip>}"
POD_CIDR="10.244.0.0/16"

echo "==> Init cluster-west control plane..."
sudo kubeadm init \
  --apiserver-advertise-address="$CONTROL_PLANE_IP" \
  --pod-network-cidr="$POD_CIDR" \
  --kubernetes-version=v1.31.0

echo "==> Configure kubectl..."
mkdir -p "$HOME/.kube"
sudo cp /etc/kubernetes/admin.conf "$HOME/.kube/config"
sudo chown "$(id -u):$(id -g)" "$HOME/.kube/config"

echo "==> Install Calico CNI..."
kubectl apply -f https://raw.githubusercontent.com/projectcalico/calico/v3.28.0/manifests/calico.yaml

echo "==> Remove control-plane taint (single-node workshop mode)..."
kubectl taint nodes --all node-role.kubernetes.io/control-plane- 2>/dev/null || true

echo ""
echo "==> Save join command for worker nodes..."
kubeadm token create --print-join-command
