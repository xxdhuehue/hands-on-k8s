# Runbook — 从零到跑通

> 一份"照着做就能把整套系统跑起来"的操作手册。适用于本仓库
> （`xxdhuehue/hands-on-k8s`）在本地 Colima 集群上的完整流程。

## 目录

1. [总览](#1-总览)
2. [前置条件](#2-前置条件)
3. [方案 A：GitOps 全流程（推荐）](#3-方案-a-gitops-全流程推荐)
4. [方案 B：本地快速跑通](#4-方案-b-本地快速跑通)
5. [验证](#5-验证)
6. [CI/CD 流水线](#6-cicd-流水线)
7. [环境提升（dev → int → prod）](#7-环境提升dev--int--prod)
8. [常见问题](#8-常见问题)
9. [常用命令速查](#9-常用命令速查)

---

## 1. 总览

一套微服务 Demo：React 前端 + Java 后端 + Kafka + PostgreSQL，用 ArgoCD（GitOps）部署在
Kubernetes 的三个环境（dev / int / prod）里。

```
浏览器 ──▶ order-frontend(nginx) ──/api──▶ order-service(Spring Boot)
                                              ├─▶ PostgreSQL（存订单）
                                              └─▶ Kafka（发事件）
```

| 组件 | 技术 | Helm chart |
|------|------|-----------|
| 前端 | React + nginx | `charts/order-frontend` |
| 后端 | Java 21 · Spring Boot | `charts/order-service` |
| 消息 | Kafka (KRaft) | `charts/kafka` |
| 存储 | PostgreSQL 17 | `charts/postgres` |
| 部署 | ArgoCD (GitOps) | `argocd/` |
| 构建 | GitHub Actions | `.github/workflows/ci.yml` |

**环境与分支映射：**

| 环境 | 分支 | 命名空间 |
|------|------|---------|
| DEV | `main` | `dev` |
| INT | `release` | `int` |
| PROD | `prod` | `prod` |

---

## 2. 前置条件

```bash
# 本地工具（版本仅供参考）
colima      # 0.10+
docker      # 29.x
kubectl     # 1.35+
helm        # 3.x / 4.x
git
```

需要一个 **GitHub 仓库**（本仓库 `xxdhuehue/hands-on-k8s`，含 `main` / `release` / `prod`
三个分支），且 GHCR 上的镜像 package 是 **Public**。

---

## 3. 方案 A：GitOps 全流程（推荐）

这是项目设计的完整流水线：**push → CI 构建 → 推 GHCR → ArgoCD 部署 → 浏览器访问**。

### 3.1 启动集群

```bash
colima start --cpu 4 --memory 8 --kubernetes   # 内存给足 8G
kubectl config use-context colima
kubectl get nodes                               # 应看到 Ready 的 colima 节点
```

### 3.2 安装 ArgoCD

```bash
kubectl create namespace argocd
# 必须用 --server-side：applicationsets CRD 太大，client-side apply 会报 "Too long"
kubectl apply --server-side -n argocd -f \
  https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl -n argocd rollout status deploy/argocd-server
```

### 3.3 安装 ingress-nginx

Colima 的 k3s 默认没有 ingress controller：

```bash
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
helm repo update
helm install ingress-nginx ingress-nginx/ingress-nginx \
  -n ingress-nginx --create-namespace \
  --set controller.service.type=NodePort \
  --set controller.service.nodePorts.http=30080
```

### 3.4 引导 app-of-apps

```bash
kubectl apply -f argocd/bootstrap/app-of-apps.yaml
```

ArgoCD 会读取 `argocd/apps/` 里的所有 Application，自动创建并同步：
kafka / postgres / order-service / order-frontend 在 dev、int、prod 各环境。

### 3.5 浏览器访问前端

```bash
# 方式 1：port-forward（最简单，无需改 hosts）
kubectl -n dev port-forward svc/order-frontend 8080:80
# 打开 http://localhost:8080

# 方式 2：Ingress（更真实，需先加 hosts）
echo "127.0.0.1 order-app.dev.local" | sudo tee -a /etc/hosts
# 打开 http://order-app.dev.local:30080
```

### 3.6 之后的日常迭代

```bash
# 改代码 → push → 全自动
git add -A && git commit -m "xxx" && git push origin main
# CI 构建镜像 → 推 GHCR → bump dev values → ArgoCD 自动部署 dev
```

---

## 4. 方案 B：本地快速跑通

不依赖 CI / ArgoCD，直接用 Helm 装，适合快速调试。

```bash
# ① 构建镜像（或用 GHCR 上已构建好的，跳过这步）
docker build -t order-service:1.0.0 app/
docker build -t order-frontend:1.0.0 frontend/

# ② 建命名空间 + 装 4 个 chart
kubectl create namespace dev

helm install kafka    charts/kafka    -n dev -f charts/kafka/values.yaml
helm install postgres charts/postgres -n dev -f charts/postgres/values.yaml
kubectl -n dev get pods -w          # 等 kafka-0 / postgres-0 就绪

helm install order-service charts/order-service   -n dev -f charts/order-service/values.yaml
helm install order-frontend charts/order-frontend -n dev -f charts/order-frontend/values.yaml

# ③ 访问
kubectl -n dev port-forward svc/order-frontend 8080:80
```

> 注意：`charts/order-service/values.yaml` 的镜像默认指向 GHCR（CI 会 bump）。
> 想用本地镜像，加 `--set image.repository=order-service --set image.tag=1.0.0 --set image.pullPolicy=Never`。

---

## 5. 验证

```bash
# 1. 全部就绪
kubectl -n dev get pods   # 4 个组件都 1/1 Running

# 2. 端到端：创建订单
curl -X POST http://localhost:8080/api/orders \
  -H 'Content-Type: application/json' \
  -d '{"customerId":"c-1","product":"Laptop","amount":1299.99}'

# 3. 数据确实落库了
kubectl -n dev exec postgres-0 -- psql -U orders -d orders -c "SELECT * FROM orders;"
# 看到 status=PROCESSED 且 PostgreSQL 里有这行 → 全链路通
```

**判定标准：** 浏览器能看到页面、创建订单后状态变 `PROCESSED`、PostgreSQL 里有记录，
且 Pod 重启后数据仍在 —— 这四条都满足即代表跑通。

---

## 6. CI/CD 流水线

`git push main` 之后发生了什么（全自动）：

```
① git push main（新 commit，SHA = abc123...）
② GitHub Actions 触发（ubuntu-latest）
③ 执行 Dockerfile（multi-stage 构建）
   ├─ app/Dockerfile       → Maven 编译 → JRE 镜像
   └─ frontend/Dockerfile  → npm build → nginx 镜像
④ push 镜像到 ghcr.io/xxdhuehue/<image>:abc123... + :latest
⑤ bump-image-tags.sh 把 charts/*/values.yaml 的 tag 改成 abc123...
⑥ 提交 "ci: bump ..." 的 commit
⑦ ArgoCD 检测到 values.yaml 变化 → 部署到 dev
```

> **Dockerfile 在哪执行？** 只在 CI（GitHub Actions）里；集群里的 Pod 只是从 GHCR **拉取**镜像。

---

## 7. 环境提升（dev → int → prod）

```bash
# 上线 INT：把 main 合进 release，再 bump int 的镜像 tag
git checkout release && git merge main && git push origin release
scripts/bump-image-tags.sh int <git-sha>
git add -A && git commit -m "promote <sha> to int" && git push origin release

# 上线 PROD
git checkout prod && git merge release && git push origin prod
scripts/bump-image-tags.sh prod <git-sha>
git add -A && git commit -m "promote <sha> to prod" && git push origin prod
```

原理：每个环境的 ArgoCD Application 用 `targetRevision` 盯不同分支（dev=main、
int=release、prod=prod），merge 分支 = 推进该环境。

---

## 8. 常见问题

| 现象 | 原因 | 解决 |
|------|------|------|
| `ImagePullBackOff` | GHCR 包不是 Public，或镜像是 amd64-only | 把 package 改 Public；确认 CI 已用 multi-arch |
| Pod 一直 `Pending` | Colima 内存不够 | `colima start --memory 8` |
| `host not found in upstream` | 前端 nginx 起得比后端早 | `kubectl -n dev delete pod -l app=order-frontend` |
| `applicationsets ... Too long` | client-side apply 的 CRD 太大 | ArgoCD 用 `--server-side` 安装 |
| kubectl `connection refused` | k3s 刚重启、API 端口还没就绪 | 等几十秒再试，或 `colima restart` |
| 镜像 tag 一直是旧的 | 本地没 `git pull` | CI 的 bump commit 在远程，`git pull` 一下 |

---

## 9. 常用命令速查

```bash
# 集群
colima status / start / stop
kubectl get nodes / ns / pods -A

# Helm（本地调试）
helm lint charts/order-service
helm template dev charts/order-service -n dev
helm list -A
helm uninstall order-service -n dev

# ArgoCD
kubectl -n argocd get applications
kubectl -n argocd get application order-service-dev -o yaml   # 看某个 app 详情
kubectl -n argocd port-forward svc/argocd-server 8081:443     # 打开 UI
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d; echo            # 拿 admin 密码

# 数据
kubectl -n dev exec postgres-0 -- psql -U orders -d orders -c '\d orders'
kubectl -n dev exec kafka-0 -- /opt/kafka/bin/kafka-topics.sh --bootstrap-server localhost:9092 --list
```
