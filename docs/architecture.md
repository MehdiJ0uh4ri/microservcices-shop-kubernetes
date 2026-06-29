# Architecture du Système 🏗️

Voici une vue d'ensemble du cluster **k3d** avec les services métier, l'infrastructure partagée et la sécurité.

![Architecture Diagram](architecture.png)

## Schéma Technique (Mermaid)
graph TD
    User["🌍 Utilisateur (Host)"]
    
    subgraph Cluster ["☸️ Cluster Kubernetes"]
        
        subgraph IngressLayer ["🛡️ Ingress & Network"]
            HAProxy["🟢 HAProxy Ingress Controller<br/>(Port 80/8080)"]
            MetalLB["🌐 MetalLB (LoadBalancer IP)"]
        end
        
        subgraph Security ["🔐 Sécurité & Configuration"]
            Vault["🔒 HashiCorp Vault (Secrets)"]
            ESO["🔑 External Secrets Operator"]
        end

        subgraph AppNamespace ["📦 Namespace: boutique-dev"]
            Frontend["🖥️ Frontend (HA 2 replicas)"]
            
            subgraph Services ["⚙️ Application Microservices (HA 2 replicas)"]
                Audit["📜 Audit Service"]
                OCR["👁️ OCR Service"]
                Cart["🛒 Cart Service"]
                Checkout["💳 Checkout Service"]
                Other["... Core Boutique Services"]
            end
            
            subgraph Databases ["💾 Persistence"]
                Redis["🔴 Redis (Shared Cart)"]
                Postgres["🐘 PostgreSQL (Audit DB)"]
            end
        end
        
        subgraph Monitoring ["📊 Observabilité"]
            Prometheus["🔥 Prometheus (Metrics)"]
            Grafana["📊 Grafana (Viz)"]
            Loki["📄 Loki (Logs - Pending)"]
        end
    end

    %% Flux de trafic
    User -->|":8080 (Hosts: *.local)"| HAProxy
    
    HAProxy -->|"boutique.local"| Frontend
    HAProxy -->|"audit.local"| Audit
    HAProxy -->|"ocr.local"| OCR
    HAProxy -->|"grafana.local"| Grafana
    
    %% Interactions
    Audit -.->|Auth & Secrets| Vault
    Frontend --> Services
    Audit --> Postgres
    Cart --> Redis

    %% Monitoring
    Prometheus -.->|Scrape| Services
    Grafana --> Prometheus
```

### 📋 Composants Clés

1.  **Répartition de Charge (HA)** : 
    - L'Ingress **HAProxy** reçoit tout le trafic.
    - Tous les services applicatifs tournent avec au moins **2 réplicas** pour garantir la continuité de service.
2.  **Gestion des Secrets** : 
    - **HashiCorp Vault** est la source de vérité pour les mots de passe (ex: `db-password`).
    - Les secrets sont injectés directement dans les Pods (`audit-service`) ou synchronisés via **External Secrets**.
3.  **Observabilité** :
    - **Prometheus** et **Grafana** offrent une visibilité en temps réel sur l'état de santé du cluster.
4.  **Stockage** :
    - Des instances dédiées de **Redis** et **PostgreSQL** gèrent la persistence des données.

---
*Dernière mise à jour : Mars 2026*
