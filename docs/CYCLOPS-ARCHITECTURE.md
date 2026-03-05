# Cyclops — Mimari Dokümanı

**Versiyon:** 1.0.0 | **Tarih:** Mart 2026 | **Platform:** OpenShift 4.x (ING Bankası)

---

## İçindekiler

1. [Proje Nedir?](#1-proje-nedir)
2. [Yüksek Seviye Mimari](#2-yüksek-seviye-mimari)
3. [Servisler ve Sorumluluklar](#3-servisler-ve-sorumluluklar)
4. [Microservice İletişim Haritası](#4-microservice-iletişim-haritası)
5. [Veri Akış Diyagramı](#5-veri-akış-diyagramı)
6. [eBPF & Inspektor Gadget](#6-ebpf--inspektor-gadget)
7. [Veritabanı Mimarisi](#7-veritabanı-mimarisi)
8. [RBAC Mimarisi](#8-rbac-mimarisi)
9. [OpenShift Route Yapısı](#9-openshift-route-yapısı)
10. [Storage Gereksinimleri](#10-storage-gereksinimleri)
11. [4 Ortam Stratejisi](#11-4-ortam-stratejisi)
12. [Helm Chart Yapısı](#12-helm-chart-yapısı)

---

## 1. Proje Nedir?

**Cyclops**, eBPF (extended Berkeley Packet Filter) teknolojisini kullanan bir OpenShift
observability platformudur. Cluster içindeki tüm workload'ların birbirleriyle nasıl iletişim
kurduğunu gerçek zamanlı olarak haritalar, deployment değişikliklerini algılar ve olası bir
kesintinin "patlama yarıçapını" (blast radius) hesaplar.

**Deployment Modeli:** Per-Cluster — her OpenShift cluster'ına ayrı bir Cyclops kurulur.
Cyclops kendi cluster'ını izler; çoklu-cluster yönetimi yoktur.

---

## 2. Yüksek Seviye Mimari

```
╔══════════════════════════════════════════════════════════════════════════════════════╗
║          ING OpenShift Cluster  —  cyclops namespace                                ║
║                                                                                      ║
║  ┌─────────────────────────────────────────────────────────────────────────────┐    ║
║  │  KULLANICI ERİŞİMİ (OpenShift Route — TLS Edge)                             │    ║
║  │                                                                             │    ║
║  │   Browser → cyclops.apps.ocp{env}01.domain.bankanet.com.tr                 │    ║
║  │                        │                                                   │    ║
║  │          ┌─────────────┴──────────────┐                                    │    ║
║  │          │  HAProxy Router (OCP)      │                                    │    ║
║  │          └─────────┬──────────┬───────┘                                    │    ║
║  │                    │          │                                             │    ║
║  │              path: /    path: /api                                         │    ║
║  │                    │          │                                             │    ║
║  │            ┌───────▼──┐  ┌───▼──────┐                                     │    ║
║  │            │ Frontend │  │ Backend  │                                      │    ║
║  │            │  :3000   │  │  :8000   │                                      │    ║
║  │            │  React   │  │ FastAPI  │                                      │    ║
║  │            └──────────┘  └────┬─────┘                                     │    ║
║  └─────────────────────────────── │ ──────────────────────────────────────────┘    ║
║                                   │ gRPC                                            ║
║  ┌─────────────────────────────── │ ──────────────────────────────────────────┐    ║
║  │  ANALIZ KATMANI                │                                           │    ║
║  │                                ▼                                           │    ║
║  │                   ┌────────────────────────┐                               │    ║
║  │                   │  Analysis Orchestrator │                               │    ║
║  │                   │       (gRPC :50051)    │                               │    ║
║  │                   └───────────┬────────────┘                               │    ║
║  │                               │ gRPC                                       │    ║
║  │                               ▼                                            │    ║
║  │                   ┌────────────────────────┐                               │    ║
║  │                   │   Ingestion Service    │                               │    ║
║  │                   │      (gRPC :50052)     │                               │    ║
║  │                   └───────────┬────────────┘                               │    ║
║  └─────────────────────────────── │ ──────────────────────────────────────────┘    ║
║                                   │ AMQP (RabbitMQ)                                 ║
║  ┌─────────────────────────────── │ ──────────────────────────────────────────┐    ║
║  │  YAZMA KATMANI                 │                                           │    ║
║  │               ┌────────────────┴────────────────┐                         │    ║
║  │               │                                 │                         │    ║
║  │     ┌─────────▼──────────┐         ┌────────────▼───────────┐             │    ║
║  │     │   Graph Writer     │         │  Timeseries Writer     │             │    ║
║  │     │   (Neo4j)          │         │  (ClickHouse)          │             │    ║
║  │     └────────────────────┘         └────────────────────────┘             │    ║
║  └───────────────────────────────────────────────────────────────────────────┘    ║
║                                                                                      ║
║  ┌───────────────────────────────────────────────────────────────────────────┐     ║
║  │  SORGULAMA KATMANI                                                        │     ║
║  │                                                                           │     ║
║  │   ┌──────────────────────┐        ┌──────────────────────┐               │     ║
║  │   │   Graph Query        │        │  Timeseries Query    │               │     ║
║  │   │   (Neo4j → UI)       │        │  (ClickHouse → UI)   │               │     ║
║  │   └──────────────────────┘        └──────────────────────┘               │     ║
║  └───────────────────────────────────────────────────────────────────────────┘     ║
║                                                                                      ║
║  ┌───────────────────────────────────────────────────────────────────────────┐     ║
║  │  eBPF KATMANI  (tüm worker node'larında çalışır)                          │     ║
║  │                                                                           │     ║
║  │   ┌──────────┐   ┌──────────┐   ┌──────────┐   ┌──────────────────────┐ │     ║
║  │   │ worker-1 │   │ worker-2 │   │ worker-3 │   │ Change Detection     │ │     ║
║  │   │  gadget  │   │  gadget  │   │  gadget  │   │ Worker (K8s API)     │ │     ║
║  │   │  pod     │   │  pod     │   │  pod     │   └──────────────────────┘ │     ║
║  │   └────┬─────┘   └────┬─────┘   └────┬─────┘                           │     ║
║  │        └──────────────┴──────────────┘                                   │     ║
║  │                        │ gRPC (:16060)                                   │     ║
║  │                        ▼                                                  │     ║
║  │              ┌──────────────────┐                                        │     ║
║  │              │ Ingestion Service│ (yukarıdaki ile aynı pod)              │     ║
║  │              └──────────────────┘                                        │     ║
║  └───────────────────────────────────────────────────────────────────────────┘     ║
╚══════════════════════════════════════════════════════════════════════════════════════╝
```

---

## 3. Servisler ve Sorumluluklar

```
┌─────────────────────────┬──────────────────────────────────────────────────────────┐
│  Servis                 │  Sorumluluk                                               │
├─────────────────────────┼──────────────────────────────────────────────────────────┤
│  frontend               │  React + TypeScript + Ant Design UI. Graph visualization, │
│                         │  Dashboard, Ayarlar. Port 3000.                           │
├─────────────────────────┼──────────────────────────────────────────────────────────┤
│  backend                │  FastAPI. REST API + WebSocket. JWT auth. PostgreSQL'de   │
│                         │  kullanıcı/cluster/analiz verilerini saklar. Port 8000.   │
├─────────────────────────┼──────────────────────────────────────────────────────────┤
│  analysis-orchestrator  │  Analiz iş akışını yönetir. Backend'den gRPC ile tetiklenir│
│                         │  Ingestion Service'i yönlendirir. Port 50051.             │
├─────────────────────────┼──────────────────────────────────────────────────────────┤
│  ingestion-service      │  Inspektor Gadget'tan gelen eBPF event'lerini alır.       │
│                         │  RabbitMQ'ya iletir. Port 50052 (gRPC) + 50053 (metrics). │
├─────────────────────────┼──────────────────────────────────────────────────────────┤
│  graph-writer           │  RabbitMQ'dan workload ilişkilerini okur → Neo4j'ye yazar.│
├─────────────────────────┼──────────────────────────────────────────────────────────┤
│  graph-query            │  Neo4j'den dependency graph ve blast radius sorgular.     │
├─────────────────────────┼──────────────────────────────────────────────────────────┤
│  timeseries-writer      │  RabbitMQ'dan network flow event'lerini okur → ClickHouse.│
├─────────────────────────┼──────────────────────────────────────────────────────────┤
│  timeseries-query       │  ClickHouse'dan zaman serisi sorgular → Frontend'e döner. │
├─────────────────────────┼──────────────────────────────────────────────────────────┤
│  change-detection-worker│  Kubernetes API'yi watch eder. Pod/Deployment/Service     │
│                         │  değişikliklerini algılar, Neo4j'ye ve RabbitMQ'ya bildirir│
├─────────────────────────┼──────────────────────────────────────────────────────────┤
│  inspektor-gadget       │  DaemonSet. Her worker node'da eBPF programları çalıştırır│
│                         │  Ağ akışı, DNS, process event'leri toplar. Port 16060 gRPC│
└─────────────────────────┴──────────────────────────────────────────────────────────┘
```

---

## 4. Microservice İletişim Haritası

```
                          ┌──────────────────┐
                          │    KULLANICI      │
                          │    (Browser)      │
                          └────────┬─────────┘
                                   │ HTTPS
                          ┌────────▼─────────┐
                          │    Frontend       │
                          │    React :3000    │
                          └────────┬─────────┘
                                   │ HTTP/REST + WebSocket
                          ┌────────▼─────────┐
                          │    Backend        │◄──── PostgreSQL (users, audits)
                          │    FastAPI :8000  │◄──── Redis (cache, sessions)
                          └────┬──────┬───────┘
                               │      │
                    gRPC :50051│      │gRPC (query)
                               │      │
            ┌──────────────────▼─┐  ┌─▼──────────────────┐
            │ Analysis           │  │  Graph Query         │◄─── Neo4j
            │ Orchestrator       │  │  :50055              │
            │ :50051             │  └─────────────────────┘
            └─────────┬──────────┘
                      │ gRPC :50052        ┌─────────────────────┐
            ┌─────────▼──────────┐         │  Timeseries Query    │◄─── ClickHouse
            │ Ingestion Service  │         │  :50056              │
            │ :50052             │         └─────────────────────┘
            └───┬────────────────┘
                │ gRPC :16060 (eBPF events)
                │
    ┌───────────▼───────────────────────────────────┐
    │           inspektor-gadget DaemonSet           │
    │  ┌─────────────┐ ┌─────────────┐ ┌──────────┐ │
    │  │  worker-1   │ │  worker-2   │ │ worker-N │ │
    │  │  gadget pod │ │  gadget pod │ │ gadget   │ │
    │  └─────────────┘ └─────────────┘ └──────────┘ │
    └───────────────────────────────────────────────┘
                │
                │ AMQP (RabbitMQ events)
    ┌───────────▼────────────────────────────┐
    │              RabbitMQ                  │
    │  exchange: cyclops.events              │
    └───────┬─────────────────┬──────────────┘
            │                 │
    ┌───────▼──────┐   ┌──────▼───────┐
    │ Graph Writer │   │  Timeseries  │
    │              │   │  Writer      │
    └───────┬──────┘   └──────┬───────┘
            │                 │
    ┌───────▼──────┐   ┌──────▼───────┐
    │    Neo4j     │   │  ClickHouse  │
    │  (Graph DB)  │   │  (TSDB)      │
    └──────────────┘   └──────────────┘

    ┌─────────────────────────────────────────┐
    │  Change Detection Worker                 │
    │  (K8s API watch — tüm namespace'ler)     │
    └──────┬──────────────────────────────────┘
           │ list/watch events
           │
    ┌──────▼───────────────┐     ┌───────────────┐
    │  Kubernetes API      │     │    Neo4j       │
    │  (ClusterRole read)  │     │  (diff yazar) │
    └──────────────────────┘     └───────────────┘
```

---

## 5. Veri Akış Diyagramı

```
  ┌───────────────────────────────────────────────────────────────────────┐
  │                   eBPF EVENT AKIŞI                                    │
  └───────────────────────────────────────────────────────────────────────┘

   Worker Node (kernel space)
  ┌──────────────────────────────────────────────────────────────────────┐
  │                                                                      │
  │   pod-A ──[TCP:8080]──► pod-B       (kernel socket layer)           │
  │          │                                                           │
  │          ▼                                                           │
  │   ┌─────────────────────┐                                           │
  │   │  eBPF Program       │  kprobes + tracepoints                    │
  │   │  (BPF bytecode)     │  network_receive / tcp_connect            │
  │   └─────────┬───────────┘                                           │
  │             │ perf ring buffer                                       │
  │             ▼                                                        │
  │   ┌─────────────────────┐                                           │
  │   │  gadget user space  │  /bin/gadgettracermanager -serve          │
  │   │  (container)        │  Port 16060 gRPC                          │
  │   └─────────┬───────────┘                                           │
  └─────────────│────────────────────────────────────────────────────────┘
                │ gRPC stream (NetworkEvent proto)
                ▼
  ┌─────────────────────────────────────────────────────────────────────┐
  │  Ingestion Service                                                   │
  │                                                                      │
  │   ┌────────────────────┐     ┌───────────────────────────────────┐  │
  │   │  gRPC Server       │────►│  Event Enricher                   │  │
  │   │  :50052            │     │  (pod label lookup, namespace)    │  │
  │   └────────────────────┘     └──────────────┬────────────────────┘  │
  │                                             │                        │
  │                              ┌──────────────▼────────────────────┐  │
  │                              │  RabbitMQ Publisher                │  │
  │                              │  exchange: cyclops.events          │  │
  │                              └───────────────────────────────────┘  │
  └─────────────────────────────────────────────────────────────────────┘
                                       │
              ┌────────────────────────┤
              │                        │
   queue: graph.events      queue: timeseries.events
              │                        │
   ┌──────────▼────────┐    ┌──────────▼────────────┐
   │   Graph Writer    │    │   Timeseries Writer   │
   │                   │    │                        │
   │  MERGE (a:Pod)    │    │  INSERT INTO events    │
   │  MERGE (b:Pod)    │    │  (ts, src, dst, bytes, │
   │  MERGE a-[:CALLS] │    │   protocol, pod_name)  │
   │  ->b              │    │   TTL: {retention}days  │
   └──────────┬────────┘    └──────────┬────────────┘
              │                        │
   ┌──────────▼────────┐    ┌──────────▼────────────┐
   │      Neo4j        │    │      ClickHouse        │
   │  (Graph Database) │    │  (Columnar TSDB)       │
   └───────────────────┘    └───────────────────────┘

  ┌───────────────────────────────────────────────────────────────────────┐
  │                   K8S CHANGE DETECTION AKIŞI                          │
  └───────────────────────────────────────────────────────────────────────┘

  ┌──────────────────────────────┐
  │  Kubernetes API Server       │
  │  (in-cluster, tüm ns)        │
  └─────────────┬────────────────┘
                │ watch stream
                ▼
  ┌──────────────────────────────┐    change detected
  │  Change Detection Worker     │───────────────────►  Neo4j
  │                              │                       (diff node)
  │  Pod ADD / DELETE / UPDATE   │───────────────────►  RabbitMQ
  │  Deployment scale event      │                       (change event)
  │  Service endpoint değişimi   │
  └──────────────────────────────┘
```

---

## 6. eBPF & Inspektor Gadget

### DaemonSet Dağılımı

```
  OpenShift Cluster
  ┌─────────────────────────────────────────────────────────────────────┐
  │                                                                     │
  │  ┌─── CONTROL PLANE ───────────────────────────────────────────┐   │
  │  │  master-1    master-2    master-3                            │   │
  │  │  ❌ gadget   ❌ gadget   ❌ gadget   (nodeAffinity: skip)    │   │
  │  └─────────────────────────────────────────────────────────────┘   │
  │                                                                     │
  │  ┌─── INFRA NODES ─────────────────────────────────────────────┐   │
  │  │  infra-1    infra-2                                          │   │
  │  │  ❌ gadget  ❌ gadget              (nodeAffinity: skip)      │   │
  │  └─────────────────────────────────────────────────────────────┘   │
  │                                                                     │
  │  ┌─── WORKER NODES ────────────────────────────────────────────┐   │
  │  │                                                             │   │
  │  │  ┌───────────────┐  ┌───────────────┐  ┌───────────────┐   │   │
  │  │  │  worker-1     │  │  worker-2     │  │  worker-N     │   │   │
  │  │  │               │  │               │  │               │   │   │
  │  │  │  ✅ gadget    │  │  ✅ gadget    │  │  ✅ gadget    │   │   │
  │  │  │  pod          │  │  pod          │  │  pod          │   │   │
  │  │  │               │  │               │  │               │   │   │
  │  │  │  [privileged] │  │  [privileged] │  │  [privileged] │   │   │
  │  │  │  [spc_t SCC]  │  │  [spc_t SCC]  │  │  [spc_t SCC]  │   │   │
  │  │  └───────┬───────┘  └───────┬───────┘  └───────┬───────┘   │   │
  │  │          └──────────────────┼──────────────────┘           │   │
  │  └────────────────────────────│──────────────────────────────┘   │
  │                                │ gRPC :16060                      │
  │                                ▼                                  │
  │                   ┌────────────────────────┐                     │
  │                   │   inspektor-gadget      │                     │
  │                   │   Service (ClusterIP)   │                     │
  │                   └────────────────────────┘                     │
  └─────────────────────────────────────────────────────────────────────┘
```

### eBPF Güvenlik Gereksinimleri

```
  ┌────────────────────────────────────────────────────────────────────┐
  │  Inspektor Gadget SCC — Zorunlu İzinler                            │
  ├────────────────────────────────────────────────────────────────────┤
  │                                                                    │
  │  SCC Type:         privileged                                      │
  │  ServiceAccount:   inspektor-gadget                                │
  │  Komut:            oc adm policy add-scc-to-user privileged        │
  │                       -z inspektor-gadget -n cyclops               │
  │                                                                    │
  │  securityContext:                                                  │
  │  ┌──────────────────────────────────────────────┐                 │
  │  │  privileged:              true               │                 │
  │  │  readOnlyRootFilesystem:  true               │                 │
  │  │  seLinuxOptions.type:     spc_t              │                 │
  │  │  capabilities.add:                           │                 │
  │  │    - SYS_ADMIN   (eBPF program yükleme)      │                 │
  │  │    - SYSLOG      (kernel log okuma)          │                 │
  │  │    - SYS_PTRACE  (process trace)             │                 │
  │  │    - SYS_RESOURCE(resource limit)            │                 │
  │  │    - IPC_LOCK    (memory locking)            │                 │
  │  │    - NET_RAW     (raw socket)                │                 │
  │  │    - NET_ADMIN   (network config)            │                 │
  │  └──────────────────────────────────────────────┘                 │
  │                                                                    │
  │  Host Volume Mounts (read-only):                                   │
  │    /host/bin  /host/etc  /host/opt  /host/usr                     │
  │    /host/run  /host/var  /host/proc                               │
  │    /sys/kernel/debug  /sys/fs/cgroup  /sys/fs/bpf                 │
  └────────────────────────────────────────────────────────────────────┘
```

---

## 7. Veritabanı Mimarisi

```
  ┌──────────────────────────────────────────────────────────────────────┐
  │  VERİTABANI KATMANI                                                  │
  └──────────────────────────────────────────────────────────────────────┘

  ┌────────────────────┐   ┌────────────────────┐   ┌──────────────────┐
  │    PostgreSQL       │   │      Neo4j          │   │   ClickHouse     │
  │    :5432            │   │   :7474 / :7687     │   │   :8123 / :9000  │
  ├────────────────────┤   ├────────────────────┤   ├──────────────────┤
  │  İlişkisel veri    │   │  Graf veritabanı    │   │  Kolon-bazlı     │
  │                    │   │  (Bolt protocol)    │   │  zaman serisi    │
  ├────────────────────┤   ├────────────────────┤   ├──────────────────┤
  │  • users           │   │  Node türleri:      │   │  Tablolar:       │
  │  • analyses        │   │  (:Pod)             │   │  network_events  │
  │  • audit_logs      │   │  (:Service)         │   │  dns_events      │
  │  • settings        │   │  (:Deployment)      │   │  process_events  │
  │  • api_keys        │   │  (:Namespace)       │   │                  │
  │                    │   │                     │   │  TTL: {N} gün    │
  │                    │   │  İlişki türleri:    │   │  (values.yaml)   │
  │                    │   │  -[:CALLS]->        │   │                  │
  │                    │   │  -[:DEPENDS_ON]->   │   │  Motor: MergeTree│
  │                    │   │  -[:IN_NAMESPACE]-> │   │  Partition: month│
  └────────┬───────────┘   └─────────┬──────────┘   └────────┬─────────┘
           │                         │                        │
           │ PVC                     │ PVC                    │ PVC
  ┌────────▼───────────┐   ┌─────────▼──────────┐   ┌────────▼─────────┐
  │  px-csi-db         │   │  px-csi-db          │   │  px-csi-db       │
  │  20Gi (default)    │   │  10Gi (default)     │   │  50Gi (default)  │
  └────────────────────┘   └────────────────────┘   └──────────────────┘

  ┌────────────────────┐   ┌────────────────────┐
  │      Redis          │   │     RabbitMQ        │
  │      :6379          │   │   :5672 / :15672    │
  ├────────────────────┤   ├────────────────────┤
  │  • Session cache   │   │  Exchange:           │
  │  • Distributed lock│   │  cyclops.events      │
  │  • Pub/Sub         │   │                     │
  │  • Rate limiting   │   │  Queue'lar:          │
  │                    │   │  graph.events        │
  │  Persistence:      │   │  timeseries.events   │
  │  AOF + RDB         │   │  change.events       │
  └────────────────────┘   └────────────────────┘
```

---

## 8. RBAC Mimarisi

```
  ┌──────────────────────────────────────────────────────────────────────┐
  │  RBAC — ServiceAccount → ClusterRole/Role Bağlantıları               │
  └──────────────────────────────────────────────────────────────────────┘

  ┌──────────────────────┐         ┌──────────────────────────────────────┐
  │  ServiceAccount:     │         │  ClusterRole:                        │
  │  cyclops-backend     ├────────►│  cyclops-cluster-observer            │
  └──────────────────────┘         │                                      │
                                   │  Tüm namespace'lerde (read-only):    │
                                   │  • pods, services, nodes             │
                                   │  • namespaces, endpoints             │
                                   │  • deployments, replicasets          │
                                   │  • daemonsets, statefulsets          │
                                   │  • jobs, cronjobs                    │
                                   │  • routes (openshift)                │
                                   │  • metrics.k8s.io/*                  │
                                   └──────────────────────────────────────┘

  ┌──────────────────────┐         ┌──────────────────────────────────────┐
  │  ServiceAccount:     │         │  ClusterRole:                        │
  │  cyclops-change-     ├────────►│  cyclops-event-watcher               │
  │  detection           │         │                                      │
  └──────────────────────┘         │  Tüm namespace'lerde (read + watch): │
                                   │  • pods, services, endpoints         │
                                   │  • deployments, replicasets          │
                                   │  • events (watch stream)             │
                                   └──────────────────────────────────────┘

  ┌──────────────────────┐         ┌──────────────────────────────────────┐
  │  ServiceAccount:     │         │  ClusterRole:                        │
  │  inspektor-gadget    ├────────►│  inspektor-gadget-cyclops            │
  └──────────────────────┘         │                                      │
         │                         │  • pods, nodes, namespaces (get/list)│
         │                         │  • configmaps (CRUD)                 │
         │                         │  • traces.gadget.kinvolk.io (CRUD)   │
         │ + privileged SCC        └──────────────────────────────────────┘
         ▼
  oc adm policy add-scc-to-user
  privileged -z inspektor-gadget
  -n cyclops

  ┌──────────────────────┐         ┌──────────────────────────────────────┐
  │  ServiceAccount:     │         │  Role (namespace-scoped):            │
  │  cyclops-app         ├────────►│  cyclops-namespace-ops               │
  │  (graph/ts writers,  │         │                                      │
  │   ingestion, etc.)   │         │  Sadece cyclops namespace:           │
  └──────────────────────┘         │  • configmaps (get, list)            │
                                   │  • secrets (get)                     │
                                   │  • pods (get, list)                  │
                                   └──────────────────────────────────────┘
```

---

## 9. OpenShift Route Yapısı

```
  İnternet / Kurumsal Ağ
         │
         │ HTTPS (443)
         ▼
  ┌──────────────────────────────────────────────────────────────────┐
  │  OpenShift HAProxy Router (Wildcard: *.apps.ocp{env}01.domain...) │
  │                                                                  │
  │  Wildcard TLS sertifikası otomatik uygulanır                     │
  │  (cert-manager / cluster wildcard cert)                          │
  └───────────────────────┬──────────────────────────────────────────┘
                          │
          cyclops.apps.ocp{env}01.domain.bankanet.com.tr
                          │
         ┌────────────────┴─────────────────┐
         │                                  │
    path: /api                          path: /
    (prefix match)                      (catch-all)
         │                                  │
  ┌──────▼──────────────────┐    ┌──────────▼────────────────┐
  │  Route: cyclops-api     │    │  Route: cyclops-ui        │
  │                         │    │                           │
  │  → Service: backend     │    │  → Service: frontend      │
  │  → Port: http (8000)    │    │  → Port: http (3000)      │
  │                         │    │                           │
  │  Timeout: 300s          │    │  Timeout: 300s            │
  │  WebSocket: enabled     │    │                           │
  │  TLS: edge              │    │  TLS: edge                │
  │  Insecure: Redirect     │    │  Insecure: Redirect       │
  └─────────────────────────┘    └───────────────────────────┘

  ┌──────────────────────────────────────────────────────────────────┐
  │  Ortam URL'leri                                                   │
  ├──────────────────────────────────────────────────────────────────┤
  │  test │ cyclops.apps.ocptest01.domain.bankanet.com.tr            │
  │  pre  │ cyclops.apps.ocppre01.domain.bankanet.com.tr             │
  │  dr   │ cyclops.apps.ocpdr01.domain.bankanet.com.tr              │
  │  prod │ cyclops.apps.ocpprod01.domain.bankanet.com.tr            │
  └──────────────────────────────────────────────────────────────────┘
```

---

## 10. Storage Gereksinimleri

```
  ┌────────────────────────────────────────────────────────────────────────────┐
  │  PVC TABLOSU — StorageClass: px-csi-db (Portworx)                          │
  ├─────────────────────┬──────────┬──────────┬──────────┬──────────┬──────────┤
  │  PVC Adı            │  test    │  pre     │  dr      │  prod    │  Access  │
  ├─────────────────────┼──────────┼──────────┼──────────┼──────────┼──────────┤
  │  postgresql-data    │  5Gi     │  20Gi    │  20Gi    │  50Gi    │  RWO     │
  │  neo4j-data         │  5Gi     │  10Gi    │  10Gi    │  20Gi    │  RWO     │
  │  clickhouse-data    │  10Gi    │  50Gi    │  50Gi    │  100Gi   │  RWO     │
  │  redis-data         │  1Gi     │  2Gi     │  2Gi     │  5Gi     │  RWO     │
  │  rabbitmq-data      │  2Gi     │  5Gi     │  5Gi     │  10Gi    │  RWO     │
  ├─────────────────────┼──────────┼──────────┼──────────┼──────────┼──────────┤
  │  TOPLAM             │  ~23Gi   │  ~87Gi   │  ~87Gi   │  ~185Gi  │          │
  ├─────────────────────┼──────────┼──────────┼──────────┼──────────┼──────────┤
  │  CH Retention       │  30 gün  │  90 gün  │  180 gün │  365 gün │          │
  └─────────────────────┴──────────┴──────────┴──────────┴──────────┴──────────┘

  ClickHouse TTL Politikası (values.yaml'dan otomatik üretilir):
  ┌────────────────────────────────────────────────────────────────────────────┐
  │  CREATE TABLE network_events (                                             │
  │    event_time DateTime,                                                    │
  │    ...                                                                     │
  │  ) ENGINE = MergeTree()                                                    │
  │  PARTITION BY toYYYYMM(event_time)                                         │
  │  ORDER BY (event_time, src_pod, dst_pod)                                   │
  │  TTL event_time + INTERVAL {{ .Values.clickhouse.retentionDays }} DAY      │
  └────────────────────────────────────────────────────────────────────────────┘
```

---

## 11. 4 Ortam Stratejisi

```
  ┌──────────────────────────────────────────────────────────────────────────────┐
  │  DEPLOYMENT AKIŞI                                                            │
  └──────────────────────────────────────────────────────────────────────────────┘

  Developer             Azure DevOps              OpenShift Clusters
  ──────────────────────────────────────────────────────────────────────────────

  git push ──────────► ┌─────────────────┐
  feature/main         │  Build Pipeline │
                       │                 │
                       │  1. mvn/pip/npm │
                       │  2. docker build│
                       │  3. push JFrog  │
                       │     apis-docker │
                       │     -local/     │
                       │     cyclops/    │
                       └────────┬────────┘
                                │ image tag: {git-sha}
                                ▼
                       ┌─────────────────┐
                       │ Release Pipeline│
                       └──┬──────────────┘
                          │
          ┌───────────────┼───────────────┬───────────────┐
          │               │               │               │
          ▼               ▼               ▼               ▼
  ┌──────────────┐ ┌──────────────┐ ┌──────────────┐ ┌──────────────┐
  │    TEST       │ │     PRE      │ │      DR      │ │     PROD     │
  │  ocptest01   │ │  ocppre01   │ │   ocpdr01   │ │  ocpprod01  │
  │              │ │              │ │              │ │              │
  │  Auto deploy │ │  Manual gate │ │  Manual gate │ │  Manual gate │
  │              │ │              │ │              │ │              │
  │  Replicas:   │ │  Replicas:   │ │  Replicas:   │ │  Replicas:   │
  │  backend: 1  │ │  backend: 2  │ │  backend: 1  │ │  backend: 3  │
  │              │ │              │ │              │ │              │
  │  HPA: OFF    │ │  HPA: ON     │ │  HPA: OFF    │ │  HPA: ON     │
  │              │ │              │ │              │ │              │
  │  CH: 30 gün  │ │  CH: 90 gün  │ │  CH: 180 gün │ │  CH: 365 gün │
  │  CH: 10Gi    │ │  CH: 50Gi    │ │  CH: 50Gi    │ │  CH: 100Gi   │
  └──────────────┘ └──────────────┘ └──────────────┘ └──────────────┘

  Helm komutları:
  ┌───────────────────────────────────────────────────────────────────────────┐
  │  # Test                                                                   │
  │  helm upgrade --install cyclops ./deployment/helm \                       │
  │    -f deployment/helm/values.yaml \                                       │
  │    -f deployment/helm/values-test.yaml \                                  │
  │    --namespace cyclops                                                    │
  │                                                                           │
  │  # Prod                                                                   │
  │  helm upgrade --install cyclops ./deployment/helm \                       │
  │    -f deployment/helm/values.yaml \                                       │
  │    -f deployment/helm/values-prod.yaml \                                  │
  │    --namespace cyclops                                                    │
  └───────────────────────────────────────────────────────────────────────────┘
```

---

## 12. Helm Chart Yapısı

```
  deployment/helm/
  ├── Chart.yaml                         # Metadata: name=cyclops, version=1.0.0
  ├── values.yaml                        # Tüm default değerler
  ├── values-test.yaml                   # test ortamı override
  ├── values-pre.yaml                    # pre ortamı override
  ├── values-dr.yaml                     # dr ortamı override
  ├── values-prod.yaml                   # prod ortamı override
  │
  └── templates/
      ├── _helpers.tpl                   # Shared template fonksiyonları
      │   ├── cyclops.image              # image URL builder
      │   ├── cyclops.labels             # ortak etiketler
      │   ├── cyclops.imagePullSecrets   # JFrog pull secret
      │   └── cyclops.*Url              # DB connection URL helper'ları
      │
      ├── namespace.yaml                 # Namespace tanımı
      ├── configmap.yaml                 # Uygulama config
      ├── secrets.yaml                   # DB credentials secret template
      │
      ├── rbac/
      │   ├── serviceaccounts.yaml       # 4 ServiceAccount
      │   ├── clusterroles.yaml          # cyclops-cluster-observer, event-watcher
      │   ├── clusterrolebindings.yaml
      │   ├── roles.yaml                 # cyclops-namespace-ops (ns-scoped)
      │   └── rolebindings.yaml
      │
      ├── databases/
      │   ├── postgresql.yaml            # StatefulSet + Service + PVC
      │   ├── neo4j.yaml                 # StatefulSet + Service + PVC
      │   ├── clickhouse.yaml            # StatefulSet + Service + PVC + schema ConfigMap
      │   ├── redis.yaml                 # StatefulSet + Service + PVC
      │   └── rabbitmq.yaml              # StatefulSet + Service + PVC
      │
      ├── services/
      │   ├── backend.yaml               # Deployment + Service + HPA(opt)
      │   ├── frontend.yaml              # Deployment + Service
      │   ├── analysis-orchestrator.yaml # Deployment + Service
      │   ├── ingestion-service.yaml     # Deployment + Service + HPA(opt)
      │   ├── graph-writer.yaml          # Deployment
      │   ├── graph-query.yaml           # Deployment + Service
      │   ├── timeseries-writer.yaml     # Deployment
      │   ├── timeseries-query.yaml      # Deployment + Service
      │   └── change-detection-worker.yaml # Deployment
      │
      ├── inspektor-gadget/
      │   ├── scc-setup.yaml             # SCC manifest (oc adm policy komutu)
      │   ├── rbac.yaml                  # ClusterRole + ClusterRoleBinding
      │   └── daemonset.yaml             # DaemonSet + ConfigMap + Service
      │
      └── routes/
          └── routes.yaml                # cyclops-ui + cyclops-api Routes

  ┌────────────────────────────────────────────────────────────────────────────┐
  │  helm template çıktısı (helm template . --values values-prod.yaml):        │
  ├────────────────────────────────────────────────────────────────────────────┤
  │  Kind                    Sayı                                              │
  │  ─────────────────────── ────                                              │
  │  Namespace               1                                                 │
  │  ConfigMap               3                                                 │
  │  Secret                  1                                                 │
  │  ServiceAccount          4                                                 │
  │  ClusterRole             3                                                 │
  │  ClusterRoleBinding      3                                                 │
  │  Role                    1                                                 │
  │  RoleBinding             1                                                 │
  │  StatefulSet             5  (PG, Neo4j, CH, Redis, RabbitMQ)              │
  │  Deployment              9  (backend, frontend, orchestrator, ingestion,   │
  │                              graph-writer, graph-query, ts-writer,         │
  │                              ts-query, change-detection-worker)            │
  │  DaemonSet               1  (inspektor-gadget)                            │
  │  Service                 14                                                │
  │  HorizontalPodAutoscaler 2  (backend + ingestion, prod'da enabled)        │
  │  Route                   2  (cyclops-ui, cyclops-api)                     │
  │  ─────────────────────── ────                                              │
  │  TOPLAM                  50 kaynak                                         │
  └────────────────────────────────────────────────────────────────────────────┘
```

---

## Image Registry

```
  JFrog Artifactory: techrepo.domain.bankanet.com.tr:443
  ├── apis-docker-local/cyclops/
  │   ├── backend:{tag}
  │   ├── frontend:{tag}
  │   ├── analysis-orchestrator:{tag}
  │   ├── ingestion-service:{tag}
  │   ├── graph-writer:{tag}
  │   ├── graph-query:{tag}
  │   ├── timeseries-writer:{tag}
  │   ├── timeseries-query:{tag}
  │   └── change-detection-worker:{tag}
  │
  └── apis-docker-local/thirdparty/   (mirror'lanan 3rd party image'lar)
      └── inspektor-gadget:v0.48.0    (kaynak: ghcr.io/inspektor-gadget/...)

  imagePullSecret: jfrog-pull-secret
  (her namespace'de elle oluşturulur, Helm kapsam dışı)

  oc create secret docker-registry jfrog-pull-secret \
    --docker-server=techrepo.domain.bankanet.com.tr:443 \
    --docker-username=<user> \
    --docker-password=<token> \
    -n cyclops
```

---

*Cyclops Mimari Dokümanı v1.0.0 — Mart 2026*
