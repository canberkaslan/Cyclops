# Cyclops Local Development Setup

Bu rehber, Cyclops'i minikube üzerinde local development için kurmanızı sağlar.

## 🚀 Hızlı Başlangıç

### Ön Gereksinimler

```bash
# Docker kurulu ve çalışıyor olmalı
docker --version

# Minikube kurulumu (if not installed)
curl -LO https://storage.googleapis.com/minikube/releases/latest/minikube-darwin-amd64
sudo install minikube-darwin-amd64 /usr/local/bin/minikube

# kubectl kurulumu (if not installed)  
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/darwin/amd64/kubectl"
chmod +x kubectl
sudo mv kubectl /usr/local/bin/kubectl
```

### Minikube Başlatma

```bash
# Minikube'u başlat (yeterli resource ile)
minikube start \
  --cpus=4 \
  --memory=8g \
  --disk-size=50g \
  --driver=docker

# Ingress addon'unu etkinleştir
minikube addons enable ingress

# Dashboard (optional)
minikube addons enable dashboard
minikube addons enable metrics-server
```

### Cyclops Deployment

```bash
# Proje klasörüne git
cd cyclops/deployment/kubernetes-manifests

# Tüm manifest'leri uygula (sıralı)
kubectl apply -f 01-namespace.yaml
kubectl apply -f 02-rbac.yaml
kubectl apply -f 03-configmaps.yaml
kubectl apply -f 04-secrets.yaml

# Veritabanlarını başlat
kubectl apply -f 05-postgresql.yaml
kubectl apply -f 06-redis.yaml
kubectl apply -f 08-clickhouse.yaml
kubectl apply -f 07-neo4j.yaml

# Veritabanlarının hazır olmasını bekle
kubectl wait --for=condition=ready pod -l app=postgresql -n cyclops --timeout=300s
kubectl wait --for=condition=ready pod -l app=redis -n cyclops --timeout=120s
kubectl wait --for=condition=ready pod -l app=clickhouse -n cyclops --timeout=300s
kubectl wait --for=condition=ready pod -l app=neo4j -n cyclops --timeout=300s

# Uygulama katmanını başlat
kubectl apply -f 08-backend.yaml
kubectl apply -f 09-frontend.yaml

# Inspektor Gadget'ı başlat
kubectl apply -f 10-inspektor-gadget.yaml

# Ingress'i başlat
kubectl apply -f 11-ingress.yaml

# Uygulamanın hazır olmasını bekle
kubectl wait --for=condition=ready pod -l app=backend -n cyclops --timeout=300s
kubectl wait --for=condition=ready pod -l app=frontend -n cyclops --timeout=120s
```

### Hosts Dosyası Güncellemesi

```bash
# Minikube IP'sini öğren
minikube ip

# /etc/hosts dosyasını güncelle
echo "$(minikube ip) cyclops.local" | sudo tee -a /etc/hosts
```

### Erişim

```bash
# Web UI'ya erişim
open http://cyclops.local

# Alternatif: Port-forward kullanarak
kubectl port-forward svc/frontend -n cyclops 3000:3000
open http://localhost:3000

# Backend API'sine erişim
curl http://cyclops.local/api/v1/health
```

**Default Credentials:**
- Username: `admin`
- Password: `admin123`

## 📊 Monitoring ve Debug

### Pod Status Kontrolü

```bash
# Tüm pod'ları kontrol et
kubectl get pods -n cyclops

# Detaylı durum
kubectl get pods -n cyclops -o wide

# Pod loglarını görüntüle
kubectl logs -l app=backend -n cyclops -f
kubectl logs -l app=frontend -n cyclops -f
kubectl logs -l app=postgresql -n cyclops

# Service'leri kontrol et
kubectl get svc -n cyclops

# Ingress kontrol
kubectl get ingress -n cyclops
```

### Database Bağlantı Testleri

```bash
# PostgreSQL test
kubectl exec -it deployment/postgresql -n cyclops -- \
  psql -U cyclops -d cyclops -c "SELECT version();"

# Redis test  
kubectl exec -it deployment/redis -n cyclops -- \
  redis-cli -a redis123 ping

# ClickHouse test
kubectl exec -it statefulset/clickhouse -n cyclops -- \
  clickhouse-client --query "SELECT version()"

# Neo4j test
kubectl exec -it statefulset/neo4j -n cyclops -- \
  cypher-shell -u neo4j -p cyclops123 "RETURN 'Neo4j is ready!' AS status"
```

### Resource Usage

```bash
# Resource kullanımını kontrol et
kubectl top pods -n cyclops
kubectl top nodes

# Persistent Volumes
kubectl get pv
kubectl get pvc -n cyclops
```

## 🔧 Troubleshooting

### Yaygın Sorunlar

**1. Pod'lar başlamıyor:**
```bash
kubectl describe pod <pod-name> -n cyclops
kubectl logs <pod-name> -n cyclops
```

**2. Database bağlantı hatası:**
```bash
# PostgreSQL pod'un hazır olduğunu kontrol et
kubectl wait --for=condition=ready pod -l app=postgresql -n cyclops

# Connection string'i kontrol et
kubectl get secret database-credentials -n cyclops -o yaml
```

**3. Ingress çalışmıyor:**
```bash
# Nginx ingress controller'ı kontrol et
kubectl get pods -n ingress-nginx

# Minikube ingress addon'u aktif mi?
minikube addons list | grep ingress
```

**4. Resource yetersizliği:**
```bash
# Minikube resource'larını artır
minikube stop
minikube start --cpus=6 --memory=12g --disk-size=80g
```

### Log Toplama

```bash
# Tüm pod loglarını topla
mkdir -p logs
kubectl logs -l app=backend -n cyclops > logs/backend.log
kubectl logs -l app=frontend -n cyclops > logs/frontend.log
kubectl logs -l app=postgresql -n cyclops > logs/postgres.log
kubectl logs -l app=clickhouse -n cyclops > logs/clickhouse.log
```

## 🧹 Cleanup

```bash
# Tüm Cyclops kaynaklarını sil
kubectl delete -f . -n cyclops

# Namespace'i sil (tüm kaynaklar silinir)
kubectl delete namespace cyclops
kubectl delete namespace gadget

# Minikube'u durdur/sil
minikube stop
# minikube delete  # Tam olarak silmek için
```

## 🔄 Update/Restart

```bash
# Backend'i yeniden başlat
kubectl rollout restart deployment/backend -n cyclops

# Frontend'i yeniden başlat  
kubectl rollout restart deployment/frontend -n cyclops

# Veritabanını yeniden başlat
kubectl rollout restart statefulset/postgresql -n cyclops
```

## 📝 Development Tips

### Local Development İçin Image Build

```bash
# Backend image build (varsa)
eval $(minikube docker-env)
docker build -t cyclops/backend:dev ./backend

# Frontend image build (varsa)  
docker build -t cyclops/frontend:dev ./frontend

# Image'ları kullan
kubectl set image deployment/backend backend=cyclops/backend:dev -n cyclops
kubectl set image deployment/frontend frontend=cyclops/frontend:dev -n cyclops
```

### Configuration Değişiklikleri

```bash
# ConfigMap'i güncelle
kubectl apply -f 03-configmaps.yaml

# Pod'ları restart et (config değişiklikleri için)
kubectl rollout restart deployment/backend -n cyclops
kubectl rollout restart deployment/frontend -n cyclops
```

---

## 🎯 Next Steps

1. Web UI'ya giriş yap (`admin` / `admin123`)
2. İlk cluster'ı ekle (minikube local cluster)
3. İlk analizi oluştur
4. Live dependency map'i görüntüle

**Sorun olursa:** GitHub Issues'a yazabilirsiniz veya loglaru paylaşın.

**Happy Coding! 🐟🌊**
