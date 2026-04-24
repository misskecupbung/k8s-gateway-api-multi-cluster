# Multi-Cluster Kubernetes with Gateway API

A hands-on workshop lab: two kubeadm clusters connected with Submariner, HTTP traffic managed by Envoy Gateway (Gateway API). No cloud provider required.

## Overview

```
Internet
    │
    ▼
┌──────────────────────────────────┐
│  cluster-west                    │
│                                  │
│  Envoy Gateway (GatewayClass)    │
│       │                          │
│   Gateway (shop-gateway)         │
│    /  ↓            /inventory ↓  │
│  store-frontend   ServiceImport  │
│  (2 replicas)     (Submariner)   │
└──────────────────────┬───────────┘
                       │ Submariner tunnel
┌──────────────────────▼───────────┐
│  cluster-east                    │
│                                  │
│  inventory-api (2 replicas)      │
│  ServiceExport → Submariner      │
└──────────────────────────────────┘
```

- **cluster-west** — frontend + Envoy Gateway, pod CIDR `10.244.0.0/16`
- **cluster-east** — inventory API, pod CIDR `10.245.0.0/16`
- **Submariner** — cross-cluster L3 connectivity, MCS ServiceExport/ServiceImport
- **Envoy Gateway** — open source Gateway API implementation (CNCF)
- **Gateway API** — HTTPRoute routes `/` to local frontend and `/inventory` to cluster-east

## Repository Structure

```
.
├── README.md
├── manifests/
│   ├── cluster-west/
│   │   ├── namespace.yaml
│   │   ├── gateway/
│   │   │   ├── gatewayclass.yaml           # Envoy GatewayClass
│   │   │   ├── gateway.yaml               # Gateway (port 80)
│   │   │   ├── httproute-local.yaml       # / → store-frontend
│   │   │   └── httproute-cross-cluster.yaml  # /inventory → ServiceImport
│   │   └── apps/
│   │       └── store-frontend.yaml
│   └── cluster-east/
│       ├── namespace.yaml
│       ├── apps/
│       │   └── inventory-api.yaml
│       └── submariner/
│           └── service-export.yaml        # MCS ServiceExport
└── scripts/
    ├── 01-prepare-nodes.sh       # All nodes, both clusters
    ├── 02-setup-cluster-west.sh  # kubeadm init + Calico, cluster-west CP
    ├── 03-setup-cluster-east.sh  # kubeadm init + Calico, cluster-east CP
    ├── 04-install-submariner.sh  # subctl deploy-broker + join
    ├── 05-install-envoy-gateway.sh  # Gateway API CRDs + Envoy Gateway
    ├── 06-deploy-apps.sh         # Deploy apps + Gateway config
    └── 07-verify.sh              # End-to-end checks
```

## Prerequisites

| Requirement | Detail |
|---|---|
| VMs | 4 × Ubuntu 22.04, 2 vCPU, 4 GB RAM |
| VM network | All nodes reach each other (UDP 4500, 4490 open for Submariner) |
| kubectl | v1.31+ |
| helm | v3 |
| subctl | Install with `curl -Ls https://get.submariner.io \| bash` |

For a single-machine workshop, you can run 2 single-node clusters (taint removed) instead of 4 VMs.

## Quick Start

### Step 1 — Prepare every node

Run on all 4 VMs:

```bash
chmod +x scripts/01-prepare-nodes.sh
./scripts/01-prepare-nodes.sh
```

### Step 2 — Initialize cluster-west

Run on the cluster-west control-plane node:

```bash
./scripts/02-setup-cluster-west.sh 192.168.1.10
```

Save the `kubeadm join` output to add worker nodes, then copy the kubeconfig:

```bash
scp user@192.168.1.10:~/.kube/config ~/kubeconfig-west
export KUBECONFIG_WEST=~/kubeconfig-west
```

### Step 3 — Initialize cluster-east

Run on the cluster-east control-plane node:

```bash
./scripts/03-setup-cluster-east.sh 192.168.1.20
```

Copy the kubeconfig:

```bash
scp user@192.168.1.20:~/.kube/config ~/kubeconfig-east
export KUBECONFIG_EAST=~/kubeconfig-east
```

### Step 4 — Connect clusters with Submariner

From your local machine (with both kubeconfigs):

```bash
export KUBECONFIG_WEST=~/kubeconfig-west
export KUBECONFIG_EAST=~/kubeconfig-east
chmod +x scripts/04-install-submariner.sh
./scripts/04-install-submariner.sh
```

Submariner deploys a broker on cluster-west and connects both clusters at L3. After this, pod IPs on cluster-east are reachable from cluster-west pods.

### Step 5 — Install Envoy Gateway on cluster-west

```bash
export KUBECONFIG=~/kubeconfig-west
chmod +x scripts/05-install-envoy-gateway.sh
./scripts/05-install-envoy-gateway.sh
```

This installs the Gateway API CRDs (standard channel v1.2.1) and Envoy Gateway v1.2.6.

### Step 6 — Deploy workloads

```bash
chmod +x scripts/06-deploy-apps.sh
./scripts/06-deploy-apps.sh
```

This deploys `store-frontend` on cluster-west, `inventory-api` on cluster-east, creates the `ServiceExport` so Submariner syncs a `ServiceImport` to cluster-west, and applies the GatewayClass, Gateway, and HTTPRoutes.

### Step 7 — Verify

```bash
chmod +x scripts/07-verify.sh
./scripts/07-verify.sh
```

Get the gateway address and test:

```bash
GW_IP=$(kubectl --kubeconfig $KUBECONFIG_WEST \
  get gateway shop-gateway -n shop \
  -o jsonpath='{.status.addresses[0].value}')

# Frontend (cluster-west)
curl -H "Host: shop.example.com" http://$GW_IP/

# Inventory API (cluster-east, cross-cluster)
curl -H "Host: shop.example.com" http://$GW_IP/inventory
```

Expected output for `/inventory`:

```json
{"cluster":"cluster-east","service":"inventory-api","items":[{"id":1,"name":"Widget","stock":42},{"id":2,"name":"Gadget","stock":7}]}
```

## Gateway API vs Ingress

**Ingress (old):**

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: shop
  annotations:
    nginx.ingress.kubernetes.io/rewrite-target: /
spec:
  rules:
    - host: shop.example.com
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: store-frontend
                port:
                  number: 80
```

Ingress puts all routing logic in one object. Advanced features (header rewrites, traffic splits, auth) go in annotations, and annotation keys differ per controller. There is no built-in way to reference a service in another cluster.

**Gateway API (this lab):**

```yaml
# infrastructure layer — cluster admin owns this
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: envoy
spec:
  controllerName: gateway.envoyproxy.io/gatewayclass-controller
---
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: shop-gateway
  namespace: shop
spec:
  gatewayClassName: envoy
  listeners:
    - name: http
      port: 80
      protocol: HTTP
      allowedRoutes:
        namespaces:
          from: Same
---
# application layer — app team owns this
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: inventory-route
  namespace: shop
spec:
  parentRefs:
    - name: shop-gateway
  rules:
    - matches:
        - path:
            type: PathPrefix
            value: /inventory
      backendRefs:
        - name: inventory-api
          group: multicluster.x-k8s.io
          kind: ServiceImport
          port: 8080
```

The `backendRefs` field in HTTPRoute can point to a `ServiceImport` (the MCS API type). This is what makes cross-cluster routing work at the Gateway layer without extra proxy configuration.

## Cleanup

On each cluster control-plane node:

```bash
sudo kubeadm reset -f
sudo rm -rf /etc/cni/net.d /etc/kubernetes ~/.kube
sudo iptables -F && sudo iptables -t nat -F && sudo iptables -t mangle -F
sudo ipvsadm --clear 2>/dev/null || true
```

## Components and versions

| Component | Version |
|---|---|
| Kubernetes | 1.31 |
| Calico | 3.28 |
| Submariner | 0.18 (subctl) |
| Gateway API CRDs | 1.2.1 (standard channel) |
| Envoy Gateway | 1.2.6 |
