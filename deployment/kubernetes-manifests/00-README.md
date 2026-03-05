# 🐟 Cyclops - Kubernetes Manifests

Bu klasör, Cyclops platformunun Kubernetes/OpenShift deployment dosyalarını içerir.

## Deployment Sırası

Dosyalar **sırayla** deploy edilmelidir:

```bash
# 1. Namespace oluştur
kubectl apply -f 01-namespace.yaml

# 2. RBAC (ServiceAccount, Role, RoleBinding)
kubectl apply -f 02-rbac.yaml

# 3. ConfigMaps
kubectl apply -f 03-configmaps.yaml

# 4. Secrets (dikkat: production'da değiştirin!)
kubectl apply -f 04-secrets.yaml

# 5. Databases

# PostgreSQL (metadata DB)
kubectl apply -f 05-postgresql.yaml

# RabbitMQ (message queue)
kubectl apply -f 06-rabbitmq.yaml

# Redis (cache)
kubectl apply -f 07-redis.yaml

# ClickHouse (time-series DB)
kubectl apply -f 08-clickhouse.yaml

# Neo4j (graph DB)
kubectl apply -f 07-neo4j.yaml

# 6. Backend Microservices
# (Henüz hazır değil - geliştirilecek)
# kubectl apply -f 10-cluster-manager.yaml
# kubectl apply -f 11-analysis-orchestrator.yaml
# kubectl apply-f 12-ingestion-service.yaml
# kubectl apply -f 13-clickhouse-writer.yaml
# kubectl apply -f 14-dependency-graph.yaml

# 7. API Gateway (Backend - FastAPI)
kubectl apply -f 15-backend.yaml

# 8. Frontend (React)
kubectl apply -f 16-frontend.yaml

# 9. Inspektor Gadget (eBPF data collection)
kubectl apply -f 17-inspektor-gadget.yaml

# 10. Ingress (external access)
kubectl apply -f 18-ingress.yaml
```

---

## Tek Komutla Deployment

```bash
# Tüm manifestleri sırayla deploy et
kubectl apply -f 01-namespace.yaml
kubectl apply -f 02-rbac.yaml
kubectl apply -f 03-configmaps.yaml
kubectl apply -f 04-secrets.yaml
kubectl apply -f 05-postgresql.yaml
kubectl apply -f 06-rabbitmq.yaml
kubectl apply -f 07-redis.yaml
kubectl apply -f 08-clickhouse.yaml
kubectl apply -f 07-neo4j.yaml
kubectl apply -f 08-backend.yaml
kubectl apply -f 16-frontend.yaml
kubectl apply -f 17-inspektor-gadget.yaml
kubectl apply -f 18-ingress.yaml
```

Veya tüm klasörü deploy et (sıralama garantisiz):
```bash
kubectl apply -f deployment/kubernetes-manifests/
```

---

## Durumu Kontrol Et

```bash
# Tüm pod'ları listele
kubectl get pods -n cyclops

# Servisleri listele
kubectl get svc -n cyclops

# Ingress'i kontrol et
kubectl get ingress -n cyclops

# Persistent Volume Claims
kubectl get pvc -n cyclops

# Tüm kaynakları göster
kubectl get all -n cyclops
```

---

## Pods'ların Hazır Olmasını Bekle

```bash
# PostgreSQL
kubectl wait --for=condition=ready pod -l app=postgresql -n cyclops --timeout=300s

# RabbitMQ
kubectl wait --for=condition=ready pod -l app=rabbitmq -n cyclops --timeout=300s

# Redis
kubectl wait --for=condition=ready pod -l app=redis -n cyclops --timeout=180s

# ClickHouse
kubectl wait --for=condition=ready pod -l app=clickhouse -n cyclops --timeout=300s

# Neo4j (single statefulset)
kubectl wait --for=condition=ready pod -l app=neo4j -n cyclops --timeout=300s

# Backend
kubectl wait --for=condition=ready pod -l app=backend -n cyclops --timeout=300s

# Frontend
kubectl wait --for=condition=ready pod -l app=frontend -n cyclops --timeout=180s
```

---

## Logs

```bash
# Backend logs
kubectl logs -n cyclops deployment/backend -f

# Frontend logs
kubectl logs -n cyclops deployment/frontend -f

# PostgreSQL logs
kubectl logs -n cyclops statefulset/postgresql -f

# RabbitMQ logs
kubectl logs -n cyclops statefulset/rabbitmq -f

# ClickHouse logs
kubectl logs -n cyclops statefulset/clickhouse -f

# Neo4j logs
kubectl logs -n cyclops statefulset/neo4j -f
```

---

## Port Forwarding (Local Access)

```bash
# Frontend (React)
kubectl port-forward -n cyclops svc/frontend 3000:3000
# http://localhost:3000

# Backend API (FastAPI)
kubectl port-forward -n cyclops svc/backend 8000:8000
# http://localhost:8000/docs

# PostgreSQL
kubectl port-forward -n cyclops svc/postgresql 5432:5432
# postgresql://cyclops:cyclops123@localhost:5432/cyclops

# RabbitMQ Management UI
kubectl port-forward -n cyclops svc/rabbitmq 15672:15672
# http://localhost:15672 (cyclops / cyclops-rabbit-2024)

# Redis
kubectl port-forward -n cyclops svc/redis 6379:6379
# redis://localhost:6379

# ClickHouse
kubectl port-forward -n cyclops svc/clickhouse 8123:8123 9000:9000
# HTTP: http://localhost:8123
# Native: localhost:9000

# Neo4j
kubectl port-forward -n cyclops svc/neo4j 7474:7474 7687:7687
# Access browser: http://localhost:7474
# Bolt connection: bolt://localhost:7687
```

---

## Cleanup (Delete All)

```bash
# Tüm Cyclops kaynaklarını sil
kubectl delete namespace cyclops

# Veya tek tek:
kubectl delete -f deployment/kubernetes-manifests/
```

---

## Production Checklist

**Deployment öncesi kontrol edilmesi gerekenler:**

- [ ] Secrets dosyasındaki şifreleri değiştir (`04-secrets.yaml`)
- [ ] PostgreSQL persistent volume boyutunu ayarla
- [ ] ClickHouse persistent volume boyutunu ayarla
- [ ] Neo4j persistent volume boyutunu ayarla
- [ ] RabbitMQ persistent volume boyutunu ayarla
- [ ] Resource limits/requests ayarla (CPU, Memory)
- [ ] Ingress TLS sertifikası ekle (Let's Encrypt / cert-manager)
- [ ] Ingress domain adını değiştir
- [ ] Backend environment variables kontrol et
- [ ] Frontend environment variables kontrol et
- [ ] Monitoring ekle (Prometheus, Grafana)
- [ ] Backup stratejisi belirle (PostgreSQL, ClickHouse, Neo4j)
- [ ] High Availability (HA) yapılandırması (replicas, PodDisruptionBudget)

---

## Dependencies

```
┌─────────────────────────────────────────────────┐
│         Cyclops Deployment Dependencies        │
└─────────────────────────────────────────────────┘

1. Namespace & RBAC (temel altyapı)
   └─▶ ConfigMaps & Secrets (konfigürasyon)
       └─▶ Databases (veri katmanı)
           ├─▶ PostgreSQL (metadata)
           ├─▶ RabbitMQ (message queue)
           ├─▶ Redis (cache)
           ├─▶ ClickHouse (time-series)
           └─▶ Neo4j (graph)
               └─▶ Backend Services (uygulama katmanı)
                   ├─▶ API Gateway
                   ├─▶ Cluster Manager
                   ├─▶ Analysis Orchestrator
                   ├─▶ Ingestion Service
                   ├─▶ ClickHouse Writer
                   └─▶ Dependency Graph
                       └─▶ Frontend (UI katmanı)
                           └─▶ Ingress (external access)
```

---

## Microservices Status

| Service | YAML Ready | Implementation | Status |
|---------|-----------|----------------|--------|
| PostgreSQL | ✅ | ✅ | Ready |
| RabbitMQ | ✅ | ✅ | Ready |
| Redis | ✅ | ✅ | Ready |
| ClickHouse | ✅ | ✅ | Ready |
| Neo4j | ✅ | ✅ | Ready |
| API Gateway | ⏳ | ⏳ | In Progress |
| Cluster Manager | ⏳ | 🔴 | Not Started |
| Analysis Orchestrator | ⏳ | 🔴 | Not Started |
| Ingestion Service | ⏳ | 🔴 | Not Started |
| ClickHouse Writer | ⏳ | 🔴 | Not Started |
| Dependency Graph | ⏳ | 🔴 | Not Started |
| Frontend | ✅ | ✅ | Ready |
| Inspektor Gadget | ✅ | ✅ | Ready |
| Ingress | ✅ | ✅ | Ready |

---

**Next Steps:**
1. ✅ RabbitMQ deployment eklendi
2. ⏳ Microservice implementations (Python gRPC services)
3. ⏳ Microservice deployment YAML'ları
4. ⏳ Integration tests

