# Architecture & design notes

## Goals

- Demonstrate an **enterprise-shaped** microservice delivery flow, not just "a pod".
- Keep the demo **runnable on a single Colima (k3s) laptop** while using production
  patterns that translate 1:1 to a real cluster.

## Application: `order-service`

Spring Boot 3.4 / Java 21, stateless by design (so HPA can scale it horizontally).

| Endpoint | Method | Behavior |
|----------|--------|----------|
| `/api/info` | GET | Returns service name + environment-specific message (from ConfigMap) |
| `/api/orders` | POST | Validates input, stores an order (`PENDING`), publishes to Kafka topic `orders` |
| `/api/orders` | GET | Lists orders |
| `/api/orders/{id}` | GET | Fetches one order |
| `/actuator/health/liveness` | GET | Liveness probe |
| `/actuator/health/readiness` | GET | Readiness probe |
| `/actuator/prometheus` | GET | Prometheus metrics |

Flow: `POST /api/orders` → `OrderService` → `OrderEventProducer` (Kafka `orders` topic)
→ `OrderEventConsumer` (same process, for demo) marks the order `PROCESSED` and
increments the `orders.consumed.total` metric.

> The in-memory store is a deliberate simplification: a production service would persist
> to a database. Keeping it stateless/in-memory keeps the demo self-contained and lets us
> demonstrate HPA without a stateful backing store.

## Frontend: `order-frontend` & pod-to-pod connectivity

React 18 (Vite) SPA, built to static assets and served by **nginx**.

```
browser ──▶ order-frontend pod (nginx) ──proxy_pass /api──▶ order-service Service
                                                            (ClusterIP, CoreDNS)
                                                            │
                                                            ▼
                                                     order-service pod(s)
```

- The browser only ever talks to the **frontend pod**; the React app uses same-origin
  `/api/...` paths.
- The nginx `location /api/` block does `proxy_pass http://order-service:8080` — this is
  the pod-to-pod hop. `order-service` is a **Service DNS name** resolved by CoreDNS to a
  stable ClusterIP, which load-balances across the backend replicas. Pods never use
  ephemeral pod IPs directly.
- The nginx config is delivered as a **ConfigMap** (`order-frontend-config`), so the
  backend address can be changed per environment without rebuilding the image.
- Probes hit `/healthz` (a lightweight nginx endpoint) rather than the SPA.

## Configuration model

- **Non-secret config** → ConfigMap `order-service-config` (injected via `envFrom`):
  `KAFKA_GROUP_ID`, `APP_MESSAGE`.
- **Sensitive config** → Secret `order-service-secret` (`kafka-bootstrap-servers`).
  Per-environment overlays override the bootstrap address.
- The application reads configuration exclusively through environment variables, so the
  same image runs unchanged in DEV/INT/PROD.

## Environments (Helm values)

Each chart has a `values.yaml` (DEV defaults) plus per-environment files
(`values-int.yaml`, `values-prod.yaml`) that ArgoCD layers on top via `helm.valueFiles`.

| Dimension | Mechanism |
|-----------|-----------|
| Namespace | ArgoCD `destination.namespace` + `CreateNamespace` (or `helm install -n <ns>`) |
| Replicas / resources / imagePullPolicy | `values*.yaml` (`replicaCount`, `resources`, `image.*`) |
| Env-specific ConfigMap values | `config.*` in `values*.yaml` |
| Kafka bootstrap / DB address | `secret.*` in `values*.yaml` |
| Ingress host | `ingress.host` in `values*.yaml` |
| HPA bounds | `hpa.*` in `values*.yaml` |
| Image registry/tag | `image.repository` + `image.tag` (bumped by CI) |

## Kafka

- **DEV / INT**: single-node **KRaft** Kafka (no ZooKeeper), deployed as a StatefulSet with
  a `volumeClaimTemplates` PVC (backed by `local-path`). A one-shot Job
  (`kafka-topic-provisioner`) creates the `orders` topic idempotently.
  `auto.create.topics.enable=false` so topics are managed explicitly.
- **PROD**: points at managed Kafka (Confluent Cloud / Amazon MSK) through the Secret; no
  in-cluster broker. To connect with TLS/SASL, add to the app's Kafka configuration:

  ```yaml
  spring:
    kafka:
      properties:
        security.protocol: SASL_SSL
        sasl.mechanism: PLAIN
        sasl.jaas.config: org.apache.kafka.common.security.plain.PlainLoginModule required \
          username="${KAFKA_USERNAME}" password="${KAFKA_PASSWORD}";
  ```

  with `KAFKA_USERNAME` / `KAFKA_PASSWORD` supplied from the Secret.

## GitOps / ArgoCD

- **App-of-apps**: a single bootstrap `Application` (`argocd/bootstrap/app-of-apps.yaml`)
  watches `argocd/apps/` and instantiates all child Applications.
- **Per-environment Applications**: one `Application` per chart + environment, pointing at
  `charts/<component>` with `helm.valueFiles` for the target env (`values.yaml`,
  `values-int.yaml`, or `values-prod.yaml`).
- **Sync policy**: `automated.prune` + `selfHeal` so the cluster always converges to Git.
- **Namespace creation**: `syncOptions: CreateNamespace=true` (the namespace is set via
  `destination.namespace`; the charts themselves are namespace-agnostic).

## Security posture

- Container runs as non-root (UID 10001) with `readOnlyRootFilesystem` and a writable
  `emptyDir` `/tmp`.
- `seccompProfile: RuntimeDefault`, dropped capabilities, `allowPrivilegeEscalation: false`.
- Pod-level `runAsNonRoot` + `fsGroup` on the Deployment securityContext.
- HPA + PDB (minAvailable) keep the service available during scaling and voluntary disruption.

## Observability

- Spring Boot Actuator exposes `/actuator/prometheus` (Micrometer Prometheus registry).
- Pod annotations (`prometheus.io/scrape`, `/actuator/prometheus`) are ready for a
  Prometheus/ServiceMonitor scrape config.
- HPA uses CPU/memory utilization from `metrics-server` (bundled in k3s).

## What to harden before real production

1. Replace placeholder `Secret` with External Secrets / SealedSecrets / Vault.
2. Use a real DB (PostgreSQL/RDS) instead of the in-memory store, with its own migration
   and secrets.
3. Pin image digests (not tags), sign images, and run them through a registry + scanner.
4. Multi-broker Kafka with `replication-factor >= 3` and TLS/SASL (or a managed Kafka).
5. Add NetworkPolicies, ResourceQuota/LimitRange per namespace, and a Pod Security
   Standard (e.g. `restricted`) admission policy.
6. Wire Prometheus/Grafana + Alertmanager, and ArgoCD notifications/SSO.
