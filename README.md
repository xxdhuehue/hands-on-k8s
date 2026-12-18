# handsonK8S — Enterprise-grade GitOps demo

A near-production Kubernetes setup on **Colima**, featuring a Spring Boot microservice
(`order-service`) with REST APIs and Kafka integration plus a React frontend
(`order-frontend`), managed with **ArgoCD (GitOps)** across three independent
environments: **DEV / INT / PROD**.

> **Just want to run it?** Follow [docs/RUNBOOK.md](docs/RUNBOOK.md) — the step-by-step
> zero-to-running guide.
>
> For a deeper design discussion, see [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
> The original "basic infra" demo was preserved under [`examples/00-basic/`](examples/00-basic/).

## Architecture

```
                         ┌─────────────────────────────────────────────┐
                         │                 Git repo                    │
                         │  app/ + frontend/ + charts/ + argocd/      │
                         └───────────────────┬─────────────────────────┘
                                             │ pull (GitOps)
                                    ┌────────▼────────┐
                                    │     ArgoCD      │  app-of-apps
                                    └────────┬────────┘
                        ┌────────────────────┼────────────────────┐
                        ▼                    ▼                    ▼
                  ┌──────────┐        ┌──────────┐        ┌──────────────┐
                  │ ns: dev  │        │ ns: int  │        │  ns: prod    │
                  │ order-svc│        │ order-svc│        │  order-svc   │
                  │ kafka    │        │ kafka    │        │  (managed    │
                  └──────────┘        └──────────┘        │   Kafka)     │
                                                          └──────────────┘
```

## Repository layout

```
app/                       Spring Boot order-service (REST + Kafka) + Dockerfile
frontend/                  React (Vite) order-frontend + nginx Dockerfile
charts/order-service/      Helm chart: backend (Deployment, Service, ConfigMap, Secret, HPA, PDB, Ingress)
charts/order-frontend/     Helm chart: frontend (nginx + React SPA, reverse-proxies /api)
charts/kafka/              Helm chart: in-cluster KRaft Kafka (DEV/INT)
charts/postgres/           Helm chart: PostgreSQL (persistent order store, DEV/INT)
deploy/ + infra/           (legacy) the previous Kustomize manifests, superseded by charts/
argocd/                    ArgoCD app-of-apps + per-environment Applications
docs/                      Architecture notes
examples/00-basic/         The original minimal demo (Pod/Deployment/Service/...)
```

## Stack summary

| Concern | Choice |
|---------|--------|
| Backend | Java 21, Spring Boot 3.4 (REST + Spring Kafka) |
| Frontend | React 18 (Vite), served by nginx, reverse-proxies `/api` to the backend |
| Messaging | Apache Kafka (Spring Kafka), topic `orders` |
| Database | PostgreSQL 17 (Spring Data JPA + Flyway migrations); in-cluster for DEV/INT, managed for PROD |
| Image build | Multi-stage Dockerfiles (Maven/Node → JRE/nginx, non-root) |
| Manifests | Helm charts (`charts/`) + per-environment values files |
| Delivery | ArgoCD (app-of-apps GitOps) |
| Env isolation | Namespaces `dev`, `int`, `prod` |

## Environment facts for Colima

This repo was verified against the following local cluster:

- **Colima** `0.10.x`, **k3s** `v1.35`, runtime **docker**, arch **aarch64**.
- `metrics-server` is bundled → **HPA works out of the box**.
- Default StorageClass is **`local-path`** → PVCs are provisioned automatically.
- **k3s runs with `--docker`** → images built with `docker build` are immediately
  available to pods (no `ctr` import needed).
- **No ingress controller is installed** (Colima's k3s disables Traefik). Install
  `ingress-nginx` (see below) for the Ingress resources to work.
- **Default 2 GiB is tight**: Kafka + order-service fit comfortably, but running all three
  environments *and* ArgoCD needs more. For the full GitOps setup use
  `colima start --cpu 4 --memory 8`.

---

## Quickstart (local, without ArgoCD)

Use this path to iterate quickly. It deploys only the **DEV** environment.

### 0. Prerequisites

```bash
colima start --kubernetes          # if not already running
kubectl config use-context colima
```

### 1. Build the images

```bash
docker build -t order-service:1.0.0 app/
docker build -t order-frontend:1.0.0 frontend/
```

Because k3s uses the Docker runtime, the images are now available to the cluster.

### 2. Create the namespace and deploy the backing services (DEV)

```bash
kubectl create namespace dev
helm install kafka    charts/kafka    -n dev -f charts/kafka/values.yaml
helm install postgres charts/postgres -n dev -f charts/postgres/values.yaml
kubectl -n dev get pods -w        # wait until kafka-0 and postgres-0 are Running
```

### 3. Deploy the applications (DEV)

```bash
helm install order-service charts/order-service   -n dev -f charts/order-service/values.yaml
helm install order-frontend charts/order-frontend -n dev -f charts/order-frontend/values.yaml
kubectl -n dev get pods,svc,hpa,ingress
```

### 4. Test the API

```bash
# Option A — port-forward (no ingress controller needed)
kubectl -n dev port-forward svc/order-service 8080:8080

# Option B — via Ingress (after installing ingress-nginx, see below)
curl -H "Host: order-service.dev.local" http://localhost:30080/api/info

# Then exercise the endpoints:
curl http://localhost:8080/api/info
curl -X POST http://localhost:8080/api/orders \
     -H 'Content-Type: application/json' \
     -d '{"customerId":"c-1001","product":"Laptop","amount":1299.99}'
curl http://localhost:8080/api/orders
```

`POST /api/orders` publishes an event to Kafka topic `orders`; the in-process
consumer reads it back and marks the order `PROCESSED` (watch the pod logs and the
`orders.consumed.total` Prometheus metric).

### 5. Demonstrate pod-to-pod connectivity

The frontend is a static React SPA served by an **nginx pod**. It never dials a backend
pod IP directly — its nginx config reverse-proxies `/api/*` to the backend **Service**:

```
browser ──▶ order-frontend pod (nginx)
                 │  proxy_pass http://order-service:8080   ← Service DNS (ClusterIP)
                 ▼
           order-service pod(s) ──▶ Kafka
```

```bash
kubectl -n dev port-forward svc/order-frontend 8080:80

# 1. nginx serves the React app
curl -s http://localhost:8080/ | head

# 2. same-origin /api/... is proxied by the frontend pod to the backend pod
curl -s http://localhost:8080/api/info
curl -s -X POST http://localhost:8080/api/orders \
     -H 'Content-Type: application/json' \
     -d '{"customerId":"c-1001","product":"Laptop","amount":1299.99}'
curl -s http://localhost:8080/api/orders

# 3. Inspect the wiring: Service -> Endpoints (which pod IPs back each Service)
kubectl -n dev get svc,endpoints
```

Key idea: pods talk to each other through **Services** (stable DNS + ClusterIP), never
through ephemeral pod IPs. `order-service:8080` resolves via CoreDNS to the backend
Service, which load-balances across the backend replicas.

---

## Installing an Ingress controller (Colima)

Colima's k3s ships **without** Traefik, so the `Ingress` resources need an ingress
controller. We standardize on **ingress-nginx**:

```bash
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
helm repo update
helm install ingress-nginx ingress-nginx/ingress-nginx \
  --create-namespace --namespace ingress-nginx \
  --set controller.service.type=NodePort \
  --set controller.service.nodePorts.http=30080 \
  --set controller.service.nodePorts.https=30443
```

Now `curl -H "Host: order-service.dev.local" http://localhost:30080/...` reaches the
DEV service (add `order-service.dev.local` to `/etc/hosts` to use it without the Host header).

---

## GitOps with ArgoCD

### 1. Push this repo to Git

ArgoCD needs a reachable Git remote (a local path is not enough).

```bash
git init
git add -A && git commit -m "enterprise k8s setup"
git remote add origin https://github.com/<your-org>/handsonK8S.git
git push -u origin main
```

Then replace the placeholder repo URL everywhere:

```bash
grep -rl "github.com/your-org/handsonK8S.git" argocd | \
  xargs sed -i '' 's#github.com/your-org/handsonK8S.git#github.com/<your-org>/handsonK8S.git#g'
```

### 2. Install ArgoCD

```bash
kubectl create namespace argocd
# Use --server-side: the applicationsets CRD is too large for client-side apply
# (kubectl >= 1.30 fails with "metadata.annotations: Too long").
kubectl apply --server-side -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl -n argocd get pods -w    # wait until ready
```

Expose the UI locally:

```bash
kubectl -n argocd port-forward svc/argocd-server 8081:443
# open https://localhost:8081  (user: admin)
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d; echo
```

### 3. Bootstrap the app-of-apps

```bash
kubectl apply -f argocd/bootstrap/app-of-apps.yaml
```

ArgoCD then creates and syncs every child Application in `argocd/apps/`:

| Application | Chart + values | Namespace |
|-------------|----------------|-----------|
| `order-service-dev` | `charts/order-service` · `values.yaml` | `dev` |
| `order-service-int` | `charts/order-service` · `values-int.yaml` | `int` |
| `order-service-prod` | `charts/order-service` · `values-prod.yaml` | `prod` |
| `order-frontend-dev` | `charts/order-frontend` · `values.yaml` | `dev` |
| `order-frontend-int` | `charts/order-frontend` · `values-int.yaml` | `int` |
| `order-frontend-prod` | `charts/order-frontend` · `values-prod.yaml` | `prod` |
| `kafka-dev` | `charts/kafka` · `values.yaml` | `dev` |
| `kafka-int` | `charts/kafka` · `values.yaml` | `int` |
| `postgres-dev` | `charts/postgres` · `values.yaml` | `dev` |
| `postgres-int` | `charts/postgres` · `values.yaml` | `int` |

After a sync, any change you push to `main` is rolled out automatically
(`automated.selfHeal` + `prune` are enabled).

---

## Environment promotion (dev → int → prod)

Each environment watches a **different git branch**, so pushing code affects only that
environment until you explicitly promote it:

| Environment | Branch | ArgoCD `targetRevision` |
|-------------|--------|-------------------------|
| dev | `main` | `main` |
| int | `release` | `release` |
| prod | `prod` | `prod` |

**Workflow — change the frontend and deploy to DEV only:**

```bash
# 1. edit the code and push. CI (GitHub Actions) builds the image, pushes it to GHCR,
#    and auto-bumps the DEV values.yaml tag — no manual build needed.
git add -A && git commit -m "frontend: add feature X"
git push origin main

# 2. ArgoCD sees the DEV values.yaml tag change and auto-deploys ONLY dev.
# 3. verify on dev: http://localhost:8080
```

int and prod stay untouched. **Promote when ready** by merging the branch forward and
bumping that environment's tag to the same image SHA:

```bash
# promote to int
git checkout release && git merge main && git push origin release
scripts/bump-image-tags.sh int <git-sha>
git add -A && git commit -m "promote <git-sha> to int" && git push origin release

# promote to prod
git checkout prod && git merge release && git push origin prod
scripts/bump-image-tags.sh prod <git-sha>
git add -A && git commit -m "promote <git-sha> to prod" && git push origin prod
```

> **Why bump the tag?** ArgoCD only redeploys when the *manifest* changes. CI tags each
> build with the git SHA, so every change is a distinct, immutable, trackable version.

---

## CI/CD (GitHub Actions)

[`.github/workflows/ci.yml`](.github/workflows/ci.yml) runs on every push to `main`:

1. Builds `order-service` and `order-frontend`.
2. Pushes them to **GHCR**: `ghcr.io/xxdhuehue/<image>:<git-sha>` + `:latest`.
3. Bumps the DEV Helm values (`charts/*/values.yaml`) via [`scripts/bump-image-tags.sh`](scripts/bump-image-tags.sh).
4. Commits the bump back to `main` → ArgoCD auto-deploys to DEV.

**One-time setup — make the images pullable.** GHCR packages are private by default, so
the cluster can't pull them. Make each package public:

- GitHub → your profile → **Packages** → `order-service` → **Package settings** →
  **Danger Zone** → **Change visibility → Public**. Repeat for `order-frontend`.

(For private images instead, add a registry `imagePullSecret` to each namespace.)

**Pull policy note:** CI sets `imagePullPolicy: Always` in the DEV values files. For INT/PROD
promotion, run `scripts/bump-image-tags.sh <env> <sha>` after merging, which does the same.

---

## Per-environment differences

| | dev | int | prod |
|--|-----|-----|------|
| replicas | 1 | 2 | 3 |
| image source | local (`order-service:1.0.0`, `Never`) | local (`IfNotPresent`) | registry `ghcr.io/<org>/order-service` (`Always`) |
| HPA min / max | 1 / 5 | 2 / 8 | 3 / 20 |
| Kafka | in-cluster (single node) | in-cluster (single node) | managed (external) |
| PDB | minAvailable 1 | minAvailable 1 | minAvailable 2 |
| Ingress host (backend) | order-service.dev.local | order-service.int.local | order-service.example.com |
| Ingress host (frontend) | order-app.dev.local | order-app.int.local | order-app.example.com |

---

## Enterprise hardening notes

- **Secrets**: `charts/*/values.yaml` holds placeholder creds. In production, never commit
  secrets to Git — use External Secrets, SealedSecrets, or Vault, and mount them into the
  same `order-service-secret` name.
- **PROD Kafka**: points at managed Kafka (Confluent Cloud / MSK) via the Secret; add
  TLS/SASL properties to the app's Kafka config when connecting (see
  [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)).
- **Image**: DEV/INT use the local image; PROD pulls a versioned, signed image from a registry.
- **Metrics**: the app exposes `/actuator/prometheus`; scrape with Prometheus + visualize
  in Grafana (HPA relies on the same CPU/memory metrics via metrics-server).

## Verification

```bash
# Resources per environment
kubectl -n dev  get deploy,rs,pods,svc,hpa,pdb,ingress
kubectl -n int  get deploy,rs,pods,svc,hpa,pdb,ingress

# HPA target (CPU utilization)
kubectl -n dev get hpa order-service --watch

# Kafka topic
kubectl -n dev exec kafka-0 -- /opt/kafka/bin/kafka-topics.sh --bootstrap-server localhost:9092 --describe --topic orders

# Load test to trigger HPA scaling
kubectl -n dev run load-generator --image=busybox -- /bin/sh -c \
  'while true; do wget -q -O- http://order-service:8080/api/orders; done'
```
