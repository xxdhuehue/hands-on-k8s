# Hands-on K8S

一个学习用的 nginx 应用，演示 Kubernetes 常用资源对象。

## 资源清单

| 文件 | 资源 | 作用 |
|------|------|------|
| `my-pod.yml` | Pod | 最基础的 Pod 示例 |
| `deployment.yaml` | Deployment | 管理 2 个副本，并挂载 ConfigMap/Secret/PVC |
| `service.yaml` | Service (NodePort) | 暴露应用到节点端口 30080 |
| `configmap.yaml` | ConfigMap | 注入环境变量 + 挂载 `index.html` 文件 |
| `secret.yaml` | Secret | 注入数据库账号密码（base64 编码） |
| `pvc.yaml` | PersistentVolumeClaim | 申请 1Gi 持久化存储 |
| `hpa.yaml` | HorizontalPodAutoscaler | 根据 CPU 利用率自动扩缩容 |

## 前置条件（Colima）

- **HPA** 依赖 metrics-server 提供 CPU/内存指标。Colima 的 Kubernetes 是 k3s，
  `metrics-server` 已内置，无需额外安装，可直接验证：
  ```bash
  kubectl get pods -n kube-system | grep metrics-server
  kubectl top pods
  ```
  且 Deployment 必须设置 `resources.requests.cpu`（已配置）。
- **PVC** 需要集群有可用的 StorageClass。Colima（k3s）自带默认存储类 `local-path`，
  会自动动态创建 PV，无需改 `pvc.yaml`。裸集群需自行开启 `storageClassName` 或创建 PV。

## 部署顺序

```bash
kubectl apply -f configmap.yaml
kubectl apply -f secret.yaml
kubectl apply -f pvc.yaml
kubectl apply -f deployment.yaml
kubectl apply -f service.yaml
kubectl apply -f hpa.yaml
```

## 验证

```bash
# 查看资源
kubectl get configmap,secret,pvc,hpa,deploy,svc

# 查看 ConfigMap 内容
kubectl describe configmap my-app-config

# 查看 Secret（值已 base64 编码）
kubectl get secret my-app-secret -o yaml
kubectl get secret my-app-secret -o jsonpath='{.data.db-username}' | base64 -d

# 访问首页（应显示 ConfigMap 里的 HTML）
# Colima 的 NodePort 直接映射到宿主机 localhost：
curl http://localhost:30080

# HPA 扩缩容
kubectl get hpa my-app-hpa --watch
kubectl top pods
```

### 手动压测触发扩容

```bash
kubectl run -i --tty load-generator --image=busybox -- /bin/sh
# 进入后执行：
while true; do wget -q -O- http://my-app-service; done
```

观察 `kubectl get hpa my-app-hpa --watch` 中副本数随 CPU 利用率上升而增加。
