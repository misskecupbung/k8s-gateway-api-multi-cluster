#!/bin/bash
# Run on the cluster-east control-plane node only.
# Pod CIDR (10.245.0.0/16) and service CIDR (10.97.0.0/12)
# must be different from cluster-west — Submariner requires non-overlapping CIDRs.

set -euo pipefail

CONTROL_PLANE_IP="${1:?Usage: $0 <control-plane-ip>}"
POD_CIDR="10.245.0.0/16"
SVC_CIDR="10.97.0.0/12"

echo "==> Init cluster-east control plane..."
sudo kubeadm init \
  --apiserver-advertise-address="$CONTROL_PLANE_IP" \
  --pod-network-cidr="$POD_CIDR" \
  --service-cidr="$SVC_CIDR" \
  --kubernetes-version=v1.31.0

echo "==> Configure kubectl..."
mkdir -p "$HOME/.kube"
sudo cp /etc/kubernetes/admin.conf "$HOME/.kube/config"
sudo chown "$(id -u):$(id -g)" "$HOME/.kube/config"

echo "==> Install Calico CNI..."
# Calico needs to know the pod CIDR when starting.
curl -sO https://raw.githubusercontent.com/projectcalico/calico/v3.28.0/manifests/calico.yaml
sed -i "s|# - name: CALICO_IPV4POOL_CIDR|- name: CALICO_IPV4POOL_CIDR|g" calico.yaml
sed -i "s|#   value: \"192.168.0.0/16\"|  value: \"$POD_CIDR\"|g" calico.yaml
kubectl apply -f calico.yaml
rm calico.yaml

echo "==> Remove control-plane taint (single-node workshop mode)..."
kubectl taint nodes --all node-role.kubernetes.io/control-plane- 2>/dev/null || true

echo ""
echo "==> Save join command for worker nodes..."
kubeadm token create --print-join-command
