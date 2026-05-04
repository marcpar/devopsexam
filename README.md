# DevOps Exam — AKS Store Demo

Kubernetes deployment of the [AKS Store Demo](https://github.com/Azure-Samples/aks-store-demo) microservices app on Azure Kubernetes Service.

## Architecture

The app is a pet store with 7 services:

```
Internet
   │
nginx Ingress (LoadBalancer)
   ├── /        → store-front  (Vue.js customer UI)
   └── /admin   → store-admin  (Vue.js admin UI)
                      │
          ┌───────────┼───────────┐
    order-service  makeline-service  product-service
    (Node.js)      (Go)              (Rust)
          │              │
       rabbitmq       mongodb
          │
   virtual-customer / virtual-worker  (Rust simulators)
```

---

## Challenge 1 — Kubernetes Manifest

**Location:** `k8s/manifest.yaml`

A single YAML file with everything needed to run the app:

1. **nginx Ingress Controller** — Namespace, RBAC, Deployment, LoadBalancer Service, IngressClass (set as cluster default)
2. **Application services** — all Deployments, StatefulSets (RabbitMQ, MongoDB), Services, Secrets, ConfigMaps
3. **Ingress rules** — routes `/` to store-front and `/admin` to store-admin

`store-front` and `store-admin` use `ClusterIP` (not LoadBalancer) so all external traffic goes through the single nginx IP.

**Deploy:**
```bash
kubectl apply -f k8s/manifest.yaml
```

---

## Challenge 2 — Terraform (3-layer)

**Location:** `terraform/`

Infrastructure is split into three independent layers, each with its own state file. Deploy them in order.

### Layer 1 — `terraform/network/`

Creates the Azure networking foundation:
- Resource Group
- Virtual Network (`10.0.0.0/8`)
- Three subnets: `snet-system`, `snet-app`, `snet-ingress`
- NSGs allowing only the necessary ports per subnet

```bash
cd terraform/network
terraform init -backend-config="key=network.tfstate" ...
terraform apply -var="environment=dev" -var="location=eastus"
```

### Layer 2 — `terraform/aks/`

Creates the AKS cluster and ACR:
- AKS with two node pools: `system` (critical addons only) and `app` (workloads)
- Cilium CNI with overlay networking and network policy enforcement
- OIDC issuer + Workload Identity enabled
- Azure Container Registry with AcrPull role for the kubelet identity
- kube-apiserver restricted to caller's public IP

```bash
cd terraform/aks
terraform init -backend-config="key=aks.tfstate" ...
terraform apply \
  -var="environment=dev" \
  -var="resource_group_name=<from network output>" \
  -var="system_subnet_id=<from network output>" \
  -var="app_subnet_id=<from network output>"
```

### Layer 3 — `terraform/apps/`

Installs cluster tooling via Helm using the AKS credentials from Layer 2:

| Tool | Chart | Purpose |
|---|---|---|
| nginx Ingress | `ingress-nginx` | External HTTP/HTTPS routing |
| cert-manager | `cert-manager` | Automatic TLS via Let's Encrypt |
| ArgoCD | `argo-cd` | GitOps — watches `k8s/` and auto-deploys |

ArgoCD is bootstrapped with an `Application` resource pointing at this repo's `k8s/` directory, so any push to `main` automatically triggers a deployment.

```bash
cd terraform/apps
terraform init -backend-config="key=apps.tfstate" ...
terraform apply \
  -var="resource_group_name=<from network output>" \
  -var="aks_cluster_name=<from aks output>" \
  -var="argocd_hostname=argocd.example.com" \
  -var="acme_email=you@example.com"
```

---

## Challenge 3 — GitHub Actions CI/CD

**Location:** `.github/workflows/`

Two pipelines:

### `ci.yml` — Continuous Integration

Triggered on every push and pull request to `main`.

```
push / PR
  │
  ├── test-node    (order-service, store-front, store-admin)
  ├── test-go      (makeline-service)
  ├── test-rust    (product-service, virtual-customer, virtual-worker)
  ├── lint-k8s     (kubeconform validates manifest.yaml)
  └── lint-terraform (fmt + validate all 3 layers)
        │
    (push to main only)
        │
  ├── build-push   (7 services built in parallel, pushed to ACR)
  │     └── tagged sha-<short-sha> + latest
  │
  └── update-manifest
        └── rewrites image refs in k8s/manifest.yaml
            commits "chore: update images to sha-xxxxxxx [skip ci]"
```

### `cd.yml` — Continuous Deployment

Triggered automatically after CI passes on `main`, or manually via `workflow_dispatch`.

```
1. Azure login (OIDC — no stored credentials)
2. Get AKS credentials
3. kubectl apply k8s/manifest.yaml
4. kubectl rollout status (all deployments + statefulsets)
5. HTTP health check via Ingress IP
6. GitHub Step Summary (✅/❌ per workload)
7. Auto rollback (kubectl rollout undo) on failure
```

**Required secrets and variables** in GitHub repo settings:

| Type | Name | Value |
|---|---|---|
| Secret | `AZURE_CLIENT_ID` | Service principal with OIDC federation |
| Secret | `AZURE_TENANT_ID` | Azure tenant ID |
| Secret | `AZURE_SUBSCRIPTION_ID` | Azure subscription ID |
| Variable | `ACR_LOGIN_SERVER` | From `terraform/aks` output |
| Variable | `AKS_CLUSTER_NAME` | From `terraform/aks` output |
| Variable | `AKS_RESOURCE_GROUP` | From `terraform/network` output |

---

## Challenge 4 (Bonus) — Helm Chart

**Location:** `charts/aks-store/`

A Helm chart that packages the full application with resource limits and network security baked in.

### Structure

```
charts/aks-store/
├── Chart.yaml
├── values.yaml          ← all tunable settings in one place
└── templates/
    ├── mongodb.yaml
    ├── rabbitmq.yaml
    ├── order-service.yaml
    ├── makeline-service.yaml
    ├── product-service.yaml
    ├── store-front.yaml
    ├── store-admin.yaml
    ├── virtual-customer.yaml
    ├── virtual-worker.yaml
    ├── ingress.yaml
    └── network-policies.yaml
```

Templates are intentionally plain — they look like regular Kubernetes YAML with a handful of `{{ .Values.x }}` slots. No helper functions, no conditionals.

### Resource limits

Every container has `requests` and `limits` defined in `values.yaml` and rendered with a single line in the template:

```yaml
resources:
  {{- toYaml .Values.orderService.resources | nindent 12 }}
```

Override any limit at deploy time:
```bash
helm upgrade --install store ./charts/aks-store \
  --set orderService.resources.limits.cpu=200m
```

### Network policies

`network-policies.yaml` contains 11 `NetworkPolicy` resources that implement a **zero-trust** model:

- **default-deny-all** — blocks all ingress and egress for every pod
- **allow-dns** — all pods can reach kube-dns (port 53) for service discovery
- One policy per service that opens only the ports it actually needs

Traffic matrix:

```
ingress-nginx    →  store-front:8080, store-admin:8081
store-front      →  order-service:3000, product-service:3002
store-admin      →  makeline-service:3001, product-service:3002
virtual-customer →  order-service:3000
virtual-worker   →  makeline-service:3001
order-service    →  rabbitmq:5672
makeline-service →  rabbitmq:5672, mongodb:27017
```

Anything not in that list is blocked at the kernel level by Cilium.

### Deploy

```bash
# with default images from ghcr.io
helm upgrade --install store ./charts/aks-store \
  --namespace pets --create-namespace

# with your own ACR images
helm upgrade --install store ./charts/aks-store \
  --namespace pets --create-namespace \
  --set registry=<acr-name>.azurecr.io \
  --set orderService.tag=sha-abc1234
```

---

## Running locally

The fastest way to run the full app on your machine is Docker Compose. No Azure account needed.

**Prerequisites:** Docker Desktop (or Docker + Docker Compose plugin)

```bash
# clone the source code (the app services live in aks-store-demo)
git clone https://github.com/Azure-Samples/aks-store-demo
cd aks-store-demo

# start everything — first run builds all images (~3 min)
docker compose up --build
```

Docker Compose starts all services in the right order (RabbitMQ and MongoDB first, then the dependent services). Once it's up:

| URL | What you see |
|---|---|
| http://localhost:8080 | Store front — browse and order pets |
| http://localhost:8081 | Store admin — manage orders and products |
| http://localhost:15672 | RabbitMQ management UI (user: `username` / pass: `password`) |
| http://localhost:3000/health | order-service health |
| http://localhost:3001/health | makeline-service health |
| http://localhost:3002/health | product-service health |

**Useful commands:**

```bash
# stop everything (keeps data volumes)
docker compose down

# stop and wipe all data
docker compose down -v

# rebuild one service after a code change
docker compose up --build store-front

# tail logs for a specific service
docker compose logs -f order-service
```

**How the services depend on each other:**

```
rabbitmq  ──healthy──►  order-service
                         makeline-service

mongodb   ──healthy──►  makeline-service

order-service  ──healthy──►  virtual-customer
makeline-service ──healthy──►  virtual-worker

product-service
order-service    ──►  store-front
product-service
makeline-service ──►  store-admin
```

Virtual customer and virtual worker run automatically and place/fulfill orders in the background (30 orders/hour and 20 orders/hour by default).

---

## Configuring the CI/CD pipeline

The GitHub Actions pipelines need permission to push images to ACR and deploy to AKS. This is done with an Azure service principal using **OIDC federation** — no passwords or long-lived secrets are stored anywhere.

### Step 1 — Create a service principal

```bash
# set your values
SUBSCRIPTION_ID=$(az account show --query id -o tsv)
REPO="your-github-username/devopsexam"

# create the service principal
az ad sp create-for-rbac \
  --name "sp-devopsexam-cicd" \
  --role Contributor \
  --scopes /subscriptions/$SUBSCRIPTION_ID \
  --json-auth
```

Note the output — you need `clientId`, `tenantId`, and `subscriptionId`.

### Step 2 — Add OIDC federated credentials

This lets GitHub Actions authenticate as the service principal without a password.

```bash
APP_ID="<clientId from above>"

# allow CI workflow (runs on PRs and pushes to main)
az ad app federated-credential create \
  --id $APP_ID \
  --parameters '{
    "name": "github-ci",
    "issuer": "https://token.actions.githubusercontent.com",
    "subject": "repo:'"$REPO"':ref:refs/heads/main",
    "audiences": ["api://AzureADTokenExchange"]
  }'

# allow CD workflow (triggered by workflow_run)
az ad app federated-credential create \
  --id $APP_ID \
  --parameters '{
    "name": "github-cd",
    "issuer": "https://token.actions.githubusercontent.com",
    "subject": "repo:'"$REPO"':environment:production",
    "audiences": ["api://AzureADTokenExchange"]
  }'
```

### Step 3 — Grant ACR and AKS permissions

```bash
ACR_ID=$(az acr show --name <your-acr-name> --query id -o tsv)
AKS_ID=$(az aks show --name <your-aks-name> --resource-group <rg> --query id -o tsv)

# push images to ACR
az role assignment create \
  --assignee $APP_ID \
  --role AcrPush \
  --scope $ACR_ID

# deploy to AKS
az role assignment create \
  --assignee $APP_ID \
  --role "Azure Kubernetes Service RBAC Cluster Admin" \
  --scope $AKS_ID
```

### Step 4 — Add secrets and variables to GitHub

Go to your repo → **Settings → Secrets and variables → Actions**.

**Secrets** (Settings → Secrets):

| Name | Value |
|---|---|
| `AZURE_CLIENT_ID` | `clientId` from the service principal |
| `AZURE_TENANT_ID` | `tenantId` from the service principal |
| `AZURE_SUBSCRIPTION_ID` | your Azure subscription ID |

**Variables** (Settings → Variables):

| Name | Value | How to get it |
|---|---|---|
| `ACR_LOGIN_SERVER` | e.g. `acrmyapp.azurecr.io` | `terraform output acr_login_server` in `terraform/aks/` |
| `AKS_CLUSTER_NAME` | e.g. `aks-dev` | `terraform output cluster_name` in `terraform/aks/` |
| `AKS_RESOURCE_GROUP` | e.g. `rg-dev-wolf42` | `terraform output resource_group_name` in `terraform/network/` |

### Step 5 — Create a GitHub environment

The CD pipeline runs in a GitHub Environment called `production`, which adds an optional approval gate.

Go to **Settings → Environments → New environment** → name it `production`.

Optionally add required reviewers so every production deploy needs a manual approval.

### How it flows after setup

```
you push to main
      │
      ▼
ci.yml runs tests → builds 7 Docker images → pushes to ACR
      │
      ▼  (CI passes)
cd.yml triggers automatically
      │
      ▼
logs into Azure with OIDC (no password)
gets AKS credentials
kubectl apply k8s/manifest.yaml
waits for all rollouts
health checks the Ingress IP
posts a summary to the GitHub Actions run page
```

To trigger a deploy manually (e.g. to roll back to a specific tag):

Go to **Actions → CD → Run workflow** and enter the image tag.

---

## Deploying to Kubernetes

There are two ways to deploy: plain `kubectl` with the manifest, or Helm.

### Option A — kubectl (simple, good for one-off deploys)

**Prerequisites:** `kubectl` installed, connected to your AKS cluster.

```bash
# connect kubectl to your AKS cluster
az aks get-credentials \
  --resource-group <resource-group> \
  --name <cluster-name>

# verify the connection
kubectl get nodes
```

**Deploy the full app including the nginx ingress controller:**

```bash
kubectl apply -f k8s/manifest.yaml
```

**Watch everything come up:**

```bash
# watch pods start in the pets namespace
kubectl get pods -n pets -w

# check the ingress controller got an external IP
kubectl get service ingress-nginx-controller -n ingress-nginx
```

Once the `EXTERNAL-IP` column shows an IP address, open it in your browser.

**Update to a new image tag:**

```bash
# set a new tag for one service
kubectl set image deployment/store-front \
  store-front=<acr>.azurecr.io/store-front:sha-abc1234 \
  -n pets

# watch the rollout
kubectl rollout status deployment/store-front -n pets
```

**Roll back if something goes wrong:**

```bash
kubectl rollout undo deployment/store-front -n pets
```

---

### Option B — Helm (recommended, easier to manage and upgrade)

**Prerequisites:** `helm` v3 installed.

**First deploy:**

```bash
helm upgrade --install store ./charts/aks-store \
  --namespace pets \
  --create-namespace \
  --set registry=<acr-name>.azurecr.io
```

**Deploy with a specific image tag** (what CI/CD does after a build):

```bash
helm upgrade store ./charts/aks-store \
  --namespace pets \
  --set registry=<acr-name>.azurecr.io \
  --set orderService.tag=sha-abc1234 \
  --set storeFront.tag=sha-abc1234 \
  --set storeAdmin.tag=sha-abc1234 \
  --set makelineService.tag=sha-abc1234 \
  --set productService.tag=sha-abc1234
```

**Change a resource limit without redeploying everything:**

```bash
helm upgrade store ./charts/aks-store \
  --namespace pets \
  --reuse-values \
  --set storeFront.resources.limits.cpu=2000m
```

**Check what Helm would change before applying:**

```bash
helm diff upgrade store ./charts/aks-store --namespace pets --reuse-values
```

(requires the `helm-diff` plugin: `helm plugin install https://github.com/databus23/helm-diff`)

**Roll back to the previous release:**

```bash
helm rollback store -n pets
```

**See release history:**

```bash
helm history store -n pets
```

**Remove everything:**

```bash
helm uninstall store -n pets
```

---

### Checking the deployment

Regardless of which method you used:

```bash
# all pods should be Running
kubectl get pods -n pets

# get the external IP of the ingress
kubectl get ingress store-ingress -n pets

# view logs for a service
kubectl logs -l app=order-service -n pets --tail=50

# describe a pod if something is stuck
kubectl describe pod -l app=store-front -n pets
```

---

## Repository layout

```
devopsexam/
├── k8s/
│   └── manifest.yaml          # Challenge 1 — full app + nginx ingress controller
├── terraform/
│   ├── network/               # Challenge 2 layer 1 — VNet, subnets, NSGs
│   ├── aks/                   # Challenge 2 layer 2 — AKS cluster, ACR
│   └── apps/                  # Challenge 2 layer 3 — nginx, cert-manager, ArgoCD
├── charts/
│   └── aks-store/             # Challenge 4 — Helm chart with limits + NetworkPolicies
│       ├── Chart.yaml
│       ├── values.yaml
│       └── templates/
└── .github/
    └── workflows/
        ├── ci.yml             # Challenge 3 — test, build, push, update manifest
        └── cd.yml             # Challenge 3 — deploy to AKS, health check, rollback
```
