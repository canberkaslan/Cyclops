# 🐟 Cyclops - Microservice İsimlendirme

## Service İsimleri

| Service | Kubernetes Name | Container Name | Port | Description |
|---------|----------------|----------------|------|-------------|
| **API Gateway** | `cyclops-api` | `api-gateway` | 8000 | REST API Gateway - Frontend interface |
| **Cluster Manager** | `cyclops-cluster-mgr` | `cluster-manager` | 5001 | K8s/OpenShift cluster management |
| **Analysis Orchestrator** | `cyclops-orchestrator` | `analysis-orchestrator` | 5002 | Analysis lifecycle & scheduling |
| **Ingestion Service** | `cyclopsestion` | `ingestion-worker` | 5003 | eBPF data collection from Inspektor Gadget |
| **ClickHouse Writer** | `cyclops-writer` | `clickhouse-writer` | 5005 | RabbitMQ → ClickHouse stream writer |
| **Dependency Graph** | `cyclops-graph` | `dependency-graph` | 5004 | Neo4j interface & graph queries |
| **Change Detection Worker** | `change-detection-worker` | `change-worker` | 8001 | Periodic change detection (scalable with leader election) |

---

## Worker İsimleri

### Ingestion Service (Data Collector Worker)
**Önerilen İsim:** `cyclopsestion`

**Alternatifler:**
- ❌ `cyclops-collector` (çok genel)
- ❌ `cyclops-data-collector` (çok uzun)
- ❌ `cyclops-gadget-worker` (implementation detayı)
- ✅ **`cyclopsestion`** (kısa, açık, mikroservis mimarisinde standart)

**Açıklama:**  
"Ingestion" terimi, streaming data architectures'da gelen veriyi kabul edip işleme sokan bileşenleri ifade eder. Kafka Ingestion, Stream Ingestion gibi kullanımlar yaygındır.

---

### ClickHouse Writer (Stream Writer)
**Önerilen İsim:** `cyclops-writer`

**Alternatifler:**
- ❌ `cyclops-clickhouse-writer` (çok uzun, implementation detayı)
- ❌ `cyclops-sink` (çok genel, belirsiz)
- ❌ `cyclops-stream-writer` (orta seviye ama redundant)
- ✅ **`cyclops-writer`** (kısa, açık, ne yaptığı belli)

**Açıklama:**  
"Writer" terimi, streaming mimarilerinde veriyi son hedefine yazan bileşenleri ifade eder. Clickhouse Writer, Kafka Writer gibi kullanımlar yaygındır.

---

## Kubernetes Deployment İsimlendirme

```yaml
# Ingestion Service
apiVersion: apps/v1
kind: Deployment
metadata:
  name: cyclopsestion
  namespace: cyclops
  labels:
    app: cyclops
    component: ingestion
    tier: worker
spec:
  selector:
    matchLabels:
      app: cyclops
      component: ingestion
  template:
    metadata:
      labels:
        app: cyclops
        component: ingestion
        tier: worker
    spec:
      containers:
      - name: ingestion-worker
        image: cyclops/ingestion:latest
        ports:
        - name: grpc
          containerPort: 5003
```

```yaml
# ClickHouse Writer
apiVersion: apps/v1
kind: Deployment
metadata:
  name: cyclops-writer
  namespace: cyclops
  labels:
    app: cyclops
    component: writer
    tier: worker
spec:
  selector:
    matchLabels:
      app: cyclops
      component: writer
  template:
    metadata:
      labels:
        app: cyclops
        component: writer
        tier: worker
    spec:
      containers:
      - name: clickhouse-writer
        image: cyclops/writer:latest
        ports:
        - name: grpc
          containerPort: 5005
```

---

## Service Discovery (Internal DNS)

Kubernetes içinde servisler birbiriyle DNS üzerinden iletişim kurar:

```
cyclops-api.cyclops.svc.cluster.local:8000
cyclops-cluster-mgr.cyclops.svc.cluster.local:5001
cyclops-orchestrator.cyclops.svc.cluster.local:5002
cyclopsestion.cyclops.svc.cluster.local:5003
cyclops-graph.cyclops.svc.cluster.local:5004
cyclops-writer.cyclops.svc.cluster.local:5005
change-detection-worker.cyclops.svc.cluster.local:8001
```

Kısa isim kullanımı (aynı namespace içinde):
```
cyclops-api:8000
cyclops-cluster-mgr:5001
cyclops-orchestrator:5002
cyclopsestion:5003
cyclops-graph:5004
cyclops-writer:5005
change-detection-worker:8001
```

---

## Docker Image İsimlendirme

```bash
# Public Docker Hub
docker.io/cyclops/api-gateway:v1.0.0
docker.io/cyclops/cluster-manager:v1.0.0
docker.io/cyclops/analysis-orchestrator:v1.0.0
docker.io/cyclops/ingestion:v1.0.0
docker.io/cyclops/writer:v1.0.0
docker.io/cyclops/dependency-graph:v1.0.0

# Private Registry
registry.example.com/cyclops/api-gateway:v1.0.0
registry.example.com/cyclops/cluster-manager:v1.0.0
# ...
```

---

## Environment Variables

Her servis için standart environment variables:

```bash
# Common
SERVICE_NAME=cyclopsestion
SERVICE_PORT=5003
LOG_LEVEL=info
ENVIRONMENT=production

# gRPC
GRPC_PORT=5003
GRPC_MAX_WORKERS=10

# Database connections
POSTGRES_URL=postgresql://cyclops:***@postgresql:5432/cyclops
CLICKHOUSE_URL=http://clickhouse:8123
REDIS_URL=redis://redis:6379/0
RABBITMQ_URL=amqp://cyclops:***@rabbitmq:5672/

# Service dependencies
API_GATEWAY_URL=cyclops-api:8000
CLUSTER_MANAGER_URL=cyclops-cluster-mgr:5001
ORCHESTRATOR_URL=cyclops-orchestrator:5002
```

---

## Logging & Monitoring Labels

Prometheus metrics ve logging için standart labels:

```yaml
labels:
  app: cyclops
  component: ingestion  # api, cluster-mgr, orchestrator, ingestion, writer, graph
  tier: worker          # frontend, api, worker, database
  version: v1.0.0
  environment: production
```

Prometheus metrics endpoint:
```
http://cyclopsestion:5003/metrics
http://cyclops-writer:5005/metrics
```

---

### Change Detection Worker (Scalable Background Worker)
**Önerilen İsim:** `change-detection-worker`

**Özellikler:**
- ✅ Standalone microservice (ayrı Pod olarak çalışır)
- ✅ Horizontally scalable (leader election ile)
- ✅ Redis-based leader election for HA
- ✅ Health checks: `/health`, `/ready`, `/metrics`

**Port:** 8001 (HTTP)

**Açıklama:**  
Change Detection Worker, periyodik olarak altyapı değişikliklerini tespit eden scalable bir worker'dır. PostgreSQL ve Neo4j'den veri okuyarak workload/connection değişikliklerini, risk seviyelerini ve blast radius'u hesaplar.

---

## Karar

✅ **Ingestion Service:** `cyclopsestion`  
✅ **ClickHouse Writer:** `cyclops-writer`

Bu isimler:
- Kısa ve kolay hatırlanır
- Mikroservis standartlarına uygun
- Kubernetes DNS friendly
- Implementation detaylarını gizler (flexibility)
- Streaming data architecture terminolojisiyle uyumlu

