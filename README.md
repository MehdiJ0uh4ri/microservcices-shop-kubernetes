# Projet Etude - M2 DevOps SUP DE VINCI

Projet d'etude M2 DevOps : deploiement d'une plateforme microservices complete avec chaine CI/CD, GitOps, observabilite et securite sur Kubernetes.

Deployement sur le cluster managed Infomaniak (`pck-m3l3snw`) :
- ArgoCD GitOps (`clusters/infomaniak/`)
- Traefik + Cloudflare Tunnel Zero Trust `infomaniak-k8s`
- Vault HA Raft + external-secrets-operator
- Voir [Cluster Infomaniak](#cluster-infomaniak)

Un dossier `clusters/local/` reste disponible pour un deploiement k3d en local (developpement).

---

## Architecture globale

```mermaid
graph LR
    %% --- Style Definitions ---
    classDef internet fill:#E8F0FE,stroke:#3367D6,stroke-width:1px;
    classDef cloudflare fill:#FFF3E0,stroke:#FB8C00,stroke-width:1px;
    classDef gitops fill:#E0F7FA,stroke:#00838F,stroke-width:1px;
    classDef env fill:#E8F5E9,stroke:#2E7D32,stroke-width:1px;
    classDef service fill:#E1F5FE,stroke:#0277BD,stroke-width:1px;
    classDef observability fill:#FFF8E1,stroke:#F9A825,stroke-width:1px;
    classDef infra fill:#F3E5F5,stroke:#7B1FA2,stroke-width:1px;
    classDef injector fill:#FCE4EC,stroke:#AD1457,stroke-width:1px;

    %% --- Internet ---
    subgraph Internet
        USER([Utilisateur])
        GITLAB[GitLab CI/CD]
    end
    class USER,GITLAB internet;

    %% --- Cloudflare ---
    subgraph Cloudflare
        CF["Cloudflare Tunnel<br/>k3s-mehdi-lab"]
    end
    class CF cloudflare;

    %% --- Cluster ---
    subgraph "Cluster k3s (kube-master + kube-serv-01)"

        %% --- GitOps ---
        subgraph GitOps
            ARGO["ArgoCD<br/>App of Apps"]
        end
        class ARGO gitops;

        %% --- Environments ---
        subgraph "pe-boutique-dev"
            BOUTDEV["Frontend<br/>harbor:SHA"]
            TUNNDEV[["TunnelBinding<br/>boutique-dev"]]
            OTELDEV[OTel Collector]
        end
        class BOUTDEV,TUNNDEV,OTELDEV env;

        subgraph "pe-boutique-prod"
            AUTH[OAuth2 Proxy]
            BOUTPROD["Frontend<br/>harbor:SHA"]
            TUNNPROD[["TunnelBinding<br/>boutique"]]
            OTELPROD[OTel Collector]
        end
        class AUTH,BOUTPROD,TUNNPROD,OTELPROD env;

        %% --- Shared Services ---
        subgraph "pe-audit-service"
            AUDIT["Audit Service<br/>FastAPI + PostgreSQL"]
            TUNNAUDIT[["TunnelBinding<br/>audit"]]
        end
        class AUDIT,TUNNAUDIT service;

        subgraph "pe-ocr-service"
            OCR["OCR Service<br/>FastAPI + Tesseract"]
            TUNNOCR[["TunnelBinding<br/>ocr"]]
        end
        class OCR,TUNNOCR service;

        %% --- Observability ---
        subgraph "pe-observability"
            PROM[Prometheus]
            GRAF[Grafana]
            LOKI[Loki]
            PROMTAIL[Promtail]
            TEMPO[Tempo]
        end
        class PROM,GRAF,LOKI,PROMTAIL,TEMPO observability;

        %% --- Infrastructure ---
        subgraph Infrastructure
            VAULT[HashiCorp Vault]
            INJECT["Vault Agent Injector<br/>(sidecar webhook)"]
            ESO[External Secrets Operator]
            HARBOR[Harbor Registry]
            KC[Keycloak]
        end
        class VAULT,ESO,HARBOR,KC infra;
        class INJECT injector;
    end

    %% --- Cloudflare Routing ---
    USER -->|boutique-dev.mehdi-jouhari.fr| CF
    CF --> TUNNDEV --> BOUTDEV
    USER -->|boutique.mehdi-jouhari.fr| CF
    CF --> TUNNPROD --> AUTH --> BOUTPROD
    USER -->|grafana.mehdi-jouhari.fr| CF --> GRAF
    USER -->|audit.mehdi-jouhari.fr| CF --> TUNNAUDIT --> AUDIT
    USER -->|ocr.mehdi-jouhari.fr| CF --> TUNNOCR --> OCR

    %% --- GitOps Flow ---
    GITLAB -->|Push image| HARBOR
    GITLAB -->|Update kustomization| ARGO
    ARGO -->|Deploy| BOUTDEV
    ARGO -->|Deploy| BOUTPROD
    ARGO -->|Deploy| AUDIT
    ARGO -->|Deploy| OCR

    %% --- Secrets & Auth ---
    VAULT --> INJECT
    INJECT -->|"Inject secrets via sidecar"| AUDIT
    ESO -->|Inject secrets| AUTH
    KC -->|OIDC| AUTH

    %% --- Observability Flows ---
    PROMTAIL -->|Logs| LOKI
    PROM -->|Scrape metrics| BOUTDEV
    PROM -->|Scrape metrics| BOUTPROD
    PROM -->|Scrape metrics| AUDIT
    PROM -->|Scrape metrics| OCR

    %% --- Traces ---
    BOUTDEV -->|OTLP traces| OTELDEV -->|OTLP| TEMPO
    BOUTPROD -->|OTLP traces| OTELPROD -->|OTLP| TEMPO
    TEMPO -->|"Span metrics / remote_write"| PROM

    %% --- Dashboards ---
    LOKI --> GRAF
    PROM --> GRAF
    TEMPO --> GRAF
```

---

## Services applicatifs

| Service | Description | Namespace | URL |
|---------|-------------|-----------|-----|
| Online Boutique (dev) | E-commerce microservices - environnement de test | `pe-boutique-dev` | https://boutique-dev.mehdi-jouhari.fr |
| Online Boutique (prod) | E-commerce microservices - environnement de production | `pe-boutique-prod` | https://boutique.mehdi-jouhari.fr |
| audit-service | Audit des evenements checkout/panier (FastAPI + PostgreSQL) | `pe-audit-service` | https://audit.mehdi-jouhari.fr |
| ocr-service | Reconnaissance optique de caracteres (FastAPI + Tesseract) | `pe-ocr-service` | https://ocr.mehdi-jouhari.fr |

### Online Boutique

Application e-commerce open source Google ([microservices-demo](https://github.com/GoogleCloudPlatform/microservices-demo)) composee de 10 microservices (frontend, cart, checkout, currency, email, payment, productcatalog, recommendation, ad, shipping).

Le frontend est personnalise via un `Dockerfile` dans `apps/online-boutique/frontend/` et heberge sur Harbor.

| Environnement | Acces | Auth | Image |
|---------------|-------|------|-------|
| dev | Direct (frontend) | Aucune | `harbor.mehdi-jouhari.fr/m2_projet_etude/boutique-frontend:SHA` |
| prod | Via oauth2-proxy | Keycloak (realm `boutique`) | `harbor.mehdi-jouhari.fr/m2_projet_etude/boutique-frontend:SHA` |

### audit-service

Service FastAPI qui enregistre les evenements metier (ajout panier, checkout, paiement) en base PostgreSQL.

- `POST /events` — enregistre un evenement `{type, userId, orderId, timestamp}`
- `GET /events?orderId=...` — liste les evenements d'une commande
- `POST /v1/traces` — endpoint OTLP HTTP utilise par le pipeline OTel Collector pour alimenter automatiquement la table `events` a partir des spans `checkoutservice/PlaceOrder` (voir `apps/online-boutique/base/otel-collector.yaml`)

#### Pipeline traces -> audit

```
checkoutservice -> opentelemetry-collector
                        |-- traces       -> Tempo (observability)
                        +-- traces/audit -> filter PlaceOrder -> audit-service /v1/traces -> PostgreSQL
```

Le filtre conserve uniquement les spans `service.name=checkoutservice` et `name=hipstershop.CheckoutService/PlaceOrder`. Chaque span genere une ligne dans `events` (type=`checkout`).

### ocr-service

Service FastAPI qui expose Tesseract OCR via une API REST.

- `POST /ocr` — accepte un fichier image en multipart, retourne le texte extrait

---

## Pipeline CI/CD

```mermaid
flowchart LR
    PUSH([git push\nmain]) --> TEST

    subgraph TEST[Stage: test]
        T1[test-ocr\npytest]
        T2[test-audit\npytest]
    end

    TEST --> SECURITY

    subgraph SECURITY[Stage: security]
        S1[semgrep-sast]
        S2[trivy-ocr\n--ignore-unfixed]
        S3[trivy-audit\n--ignore-unfixed]
    end

    SECURITY --> BUILD

    subgraph BUILD[Stage: build - runner home-cluster]
        B1[build-ocr\nKaniko → Harbor]
        B2[build-audit\nKaniko → Harbor]
        B3[build-boutique-frontend\nKaniko → Harbor]
    end

    BUILD --> DEPLOY

    subgraph DEPLOY[Stage: deploy]
        D1[update-boutique-dev\nauto - maj kustomization dev]
        D2[promote-boutique-prod\nmanuel - maj kustomization prod]
    end

    D1 -->|ArgoCD sync| ARGODEV([pe-boutique-dev\nredeploy])
    D2 -->|ArgoCD sync| ARGOPROD([pe-boutique-prod\nredeploy])
```

### Variables CI/CD requises

| Variable | Description |
|----------|-------------|
| `HARBOR_USER` | Robot account Harbor (ex: `robot$m2_projet_etude+ci-pusher`) |
| `HARBOR_PASSWORD` | Token du robot Harbor |
| `GITLAB_PUSH_TOKEN` | Project Access Token (role Maintainer, scope write_repository) pour le commit GitOps |

### Runner CI/CD

Build via **GitLab Runner Kubernetes** deploye sur le cluster k3s (namespace `pe-gitlab-runner`).
Kaniko pousse les images directement vers Harbor via le DNS interne `harbor-core.harbor.svc.cluster.local` (HTTP, bypass Cloudflare).

---

## GitOps - ArgoCD

```mermaid
flowchart TD
    REPO[GitLab Repository] -->|surveille| APPOFAPPS

    subgraph "ArgoCD - App of Apps"
        APPOFAPPS[app-of-apps\nclusters/home/]
        APPOFAPPS --> APP1[pe-boutique-dev]
        APPOFAPPS --> APP2[pe-boutique-prod]
        APPOFAPPS --> APP3[pe-audit-service]
        APPOFAPPS --> APP4[pe-ocr-service]
        APPOFAPPS --> APP5[pe-observability]
        APPOFAPPS --> APP6[pe-gitlab-runner]
    end

    APP1 -->|kustomize\napps/online-boutique/overlays/dev| NS1[pe-boutique-dev]
    APP2 -->|kustomize\napps/online-boutique/overlays/prod| NS2[pe-boutique-prod]
    APP3 -->|helm\napps/audit-service/k8s| NS3[pe-audit-service]
    APP4 -->|helm\napps/ocr-service/k8s| NS4[pe-ocr-service]
    APP5 -->|helm umbrella\ninfrastructure/observability\nPrometheus+Grafana+Loki+Tempo| NS5[pe-observability]
    APP6 -->|helm\ninfrastructure/gitlab-runner| NS6[pe-gitlab-runner]
```

Le pattern **App of Apps** permet a ArgoCD de gerer lui-meme ses applications depuis le depot Git.
Toutes les applications sont dans le `AppProject` `projet-etude` qui restreint les namespaces et registries autorises.

### Workflow de promotion d'image

```mermaid
sequenceDiagram
    participant Dev as Developpeur
    participant Git as GitLab
    participant CI as GitLab CI
    participant Harbor as Harbor Registry
    participant Argo as ArgoCD
    participant K8s as Kubernetes

    Dev->>Git: git push (modif frontend)
    Git->>CI: declenche pipeline
    CI->>CI: test + security
    CI->>Harbor: kaniko build & push :SHA + :dev
    CI->>Git: commit kustomization dev (newTag: SHA)
    Git->>Argo: webhook → refresh
    Argo->>K8s: redeploy pe-boutique-dev
    Note over Dev,K8s: Test sur boutique-dev.mehdi-jouhari.fr
    Dev->>CI: trigger manuel promote-boutique-prod
    CI->>Git: commit kustomization prod (newTag: SHA)
    Argo->>K8s: redeploy pe-boutique-prod
```

---

## Exposition publique

Les services sont exposes via **Cloudflare Tunnel Zero Trust** `infomaniak-k8s` qui pousse le trafic vers les Ingress Traefik du cluster Infomaniak. Configuration des routes via l'API Cloudflare (pas d'operateur kubernetes).

| Service | URL principale | Alias Infomaniak | Auth |
|---------|---------------|------------------|------|
| Frontend dev | https://boutique-dev.mehdi-jouhari.fr | https://boutique-dev-infomaniak.mehdi-jouhari.fr | Aucune |
| Frontend prod | https://boutique.mehdi-jouhari.fr | https://boutique-infomaniak.mehdi-jouhari.fr | Keycloak (user: demo/demo) |
| Grafana | https://grafana.mehdi-jouhari.fr | https://grafana-infomaniak.mehdi-jouhari.fr | admin / mdp Vault `grafana-admin` |
| Keycloak | https://keycloak.mehdi-jouhari.fr | https://keycloak-infomaniak.mehdi-jouhari.fr | admin / mdp Vault `keycloak-admin` |
| Harbor | https://harbor.mehdi-jouhari.fr | — | admin / mdp Vault `harbor-admin` |
| ArgoCD | https://argocd-infomaniak.mehdi-jouhari.fr | — | admin / mdp Vault initial |
| Vault | https://vault-infomaniak.mehdi-jouhari.fr | — | userpass `admin` ou root token |
| audit-service API | https://audit.mehdi-jouhari.fr | — | Aucune |
| ocr-service API | https://ocr.mehdi-jouhari.fr | — | Aucune |

---

## Secrets - HashiCorp Vault + External Secrets

```mermaid
flowchart LR
    subgraph Vault["HashiCorp Vault"]
        S1[secret/data/audit-service]
        S2[secret/data/oauth2-proxy]
        S3[secret/data/keycloak-db]
    end

    ESO[External Secrets\nOperator]
    CSS[ClusterSecretStore\nvault]

    S1 --> CSS --> ESO
    S2 --> CSS --> ESO
    S3 --> CSS --> ESO

    ESO -->|K8s Secret| AUDIT[audit-service\nPostgreSQL creds]
    ESO -->|K8s Secret| OAUTH[oauth2-proxy\ncookie + client secret]
    ESO -->|K8s Secret| KC[keycloak\nDB password]
```

Les secrets sont synchronises automatiquement toutes les heures depuis Vault vers des `Secret` Kubernetes via l'**External Secrets Operator**.

---

## Observabilite

Stack deployee dans le namespace `pe-observability` via un chart Helm umbrella.

| Composant | Role |
|-----------|------|
| **Prometheus** | Collecte des metriques cluster et services |
| **Grafana** | Dashboards (https://grafana.mehdi-jouhari.fr) |
| **Loki** | Agregation des logs |
| **Promtail** | Agent de collecte des logs sur chaque noeud |
| **Tempo** | Stockage et requetage des traces distribuees |

### Dashboards Grafana

**Projet Etude - Overview** :
- Pods running / pending / crashloopbackoff par namespace `pe-*`
- CPU et memoire par namespace (timeseries)
- Top 15 restarts par pod
- Etat des pods par namespace (table)

**Projet Etude - Distributed Tracing** :
- Services instrumentes, requetes/sec global, taux d'erreur global
- Latence P95 frontend et P99 checkoutservice (stat panels)
- Requetes/sec par service (timeseries)
- Latence P50/P95/P99 par service (timeseries)
- Taux d'erreur par service (timeseries)
- Service graph - topologie des appels entre services
- Table des dernieres traces, traces les plus lentes, traces checkout

### Distributed Tracing (OpenTelemetry + Tempo)

Chaque namespace boutique (`pe-boutique-dev`, `pe-boutique-prod`) embarque un **OpenTelemetry Collector** qui :
- Recoit les traces des 9 microservices via OTLP gRPC (`:4317`) et HTTP (`:4318`)
- Accepte aussi le format Jaeger (`:14250`, `:14268`, `:6831`)
- Forware vers Tempo (`pe-observability-tempo:4317`)

Les microservices sont configures via des patches Kustomize (`overlays/{dev,prod}/tracing-patches.yaml`) :

```yaml
env:
  - name: ENABLE_TRACING
    value: "1"
  - name: COLLECTOR_SERVICE_ADDR
    value: "opentelemetry-collector:4317"
  - name: OTEL_EXPORTER_OTLP_ENDPOINT
    value: "http://opentelemetry-collector:4318"
  - name: OTEL_SERVICE_NAME
    value: "<service-name>"
```

Le **metrics generator** de Tempo produit des metriques RED (`traces_spanmetrics_calls_total`, `traces_spanmetrics_latency_bucket`) via remote_write vers Prometheus, alimentant les panneaux du dashboard tracing.

### Regles AlertManager

Les alertes sont configurees dans `infrastructure/observability/values.yaml`.

| Alerte | Seuil `for` | Notes |
|--------|------------|-------|
| `PodCrashLooping` | 5m | Evite les faux positifs sur redemarrages transitoires |
| `PodNotReady` | 5m | Laisse le temps aux pods de demarrer |
| `PodPendingTooLong` | 10m | Coherent avec le message de description |

Inhibition : `TargetDown` est supprime quand `KubeNodeNotReady` est actif (evite la cascade d'alertes lors d'un redemarrage de noeud).

### Notifications Discord

Alertmanager publie les alertes sur Discord via le receiver natif `discord_configs` (Alertmanager >= v0.28).

Architecture en deux niveaux :

1. **Config base** (Helm values de `pe-observability.yaml`) : route par defaut vers `null` (silence `Watchdog`), active `alertmanagerConfigSelector` pour decouvrir les `AlertmanagerConfig` avec le label `alertmanagerConfig: discord`.
2. **AlertmanagerConfig CRD** (`clusters/infomaniak/alertmanager-discord.yaml`) : definit le receiver Discord en referencant le Secret K8s pour le webhook URL (pas d'URL en clair dans Git).

Flux du secret :
- Webhook stocke dans Vault : `secret/alertmanager-discord` (clef `webhook-url`)
- Synchronise dans le cluster par ExternalSecret `alertmanager-discord` (namespace `pe-observability`)
- Reference par `webhookURL.name/key` dans l'AlertmanagerConfig CRD
- Le Prometheus Operator monte automatiquement le secret dans le pod Alertmanager

### Limites memoire des services online-boutique

Les limites memoire sont definies dans `apps/online-boutique/overlays/{dev,prod}/stability-patches.yaml`.

| Service | Limite memoire |
|---------|---------------|
| `paymentservice` | 512Mi |
| `currencyservice` | 512Mi |
| `adservice` / `cartservice` | 300Mi |
| Autres services | 128-256Mi |

`paymentservice` et `currencyservice` sont des services Node.js qui etaient OOMKilled sous charge du loadgenerator avec une limite a 256Mi. Limite augmentee a 512Mi.

---

## Structure du depot

```
.
├── .gitlab-ci.yml               # Pipeline CI/CD (test, security, build, deploy)
├── apps/
│   ├── audit-service/
│   │   ├── src/                 # Code FastAPI + tests pytest
│   │   └── k8s/                 # Helm chart (PostgreSQL inclus, NetworkPolicy)
│   ├── ocr-service/
│   │   ├── src/                 # Code FastAPI + tests pytest
│   │   └── k8s/                 # Helm chart (NetworkPolicy)
│   └── online-boutique/
│       ├── base/                # Kustomize base (release.yaml + otel-collector + network-policies)
│       ├── frontend/            # Dockerfile + templates custom
│       └── overlays/
│           ├── dev/             # Overlay dev (1 replica, acces direct, tracing-patches)
│           └── prod/            # Overlay prod (oauth2-proxy, session-proxy, tracing-patches)
├── clusters/
│   ├── local/                   # ArgoCD App of Apps - cluster k3d local (dev)
│   └── infomaniak/              # ArgoCD App of Apps - cluster managed Infomaniak (production)
│       ├── app-of-apps.yaml     # Application racine
│       ├── appproject.yaml      # AppProject projet-etude
│       ├── secret-store.yaml    # ClusterSecretStore vault (ESO)
│       ├── external-secrets.yaml # ns + 9 ExternalSecret (vers Vault Infomaniak)
│       ├── pe-external-secrets.yaml # Helm install ESO
│       ├── pe-keycloak.yaml + keycloak/{postgres,keycloak}.yaml # manifests patches (secretKeyRef admin)
│       ├── pe-{harbor,observability,audit-service}.yaml # Helm avec values overrides
│       ├── pe-{boutique-dev,boutique-prod}.yaml # avec kustomize.images + patches
│       ├── pe-{gitlab-runner,ocr-service}.yaml
│       └── boutique-ingress.yaml # Ingress Traefik boutique-{dev,prod}
├── infrastructure/
│   ├── auth/                    # Keycloak + OAuth2-Proxy
│   ├── observability/           # kube-prometheus-stack + Loki + Promtail
│   ├── vault/                   # HashiCorp Vault + External Secrets
│   ├── harbor/                  # Registry Harbor
│   ├── gitlab-runner/           # GitLab Runner Kubernetes
│   └── network/                 # MetalLB + Ingress rules
└── scripts/                     # Scripts utilitaires (setup vault, keycloak, k3d)
```

---

## Network Policies

Chaque namespace applicatif applique un modele **default-deny** avec des regles d'autorisation explicites.

### pe-boutique-dev / pe-boutique-prod

Fichier : `apps/online-boutique/base/network-policies.yaml`

| NetworkPolicy | Effet |
|---------------|-------|
| `default-deny` | Bloque tout ingress et egress |
| `allow-dns` | Autorise l'egress vers kube-dns (port 53 UDP/TCP) |
| `allow-intra-namespace` | Autorise la communication entre pods du meme namespace |
| `allow-from-cloudflare-tunnel` | Autorise l'ingress depuis `cloudflare-operator-system` vers le pod `app=frontend` |
| `allow-prometheus-scraping` | Autorise l'ingress depuis `pe-observability` |
| `allow-egress-to-audit-service` | Autorise l'egress vers `pe-audit-service` sur le port 8080 |
| `allow-egress-to-ocr-service` | Autorise l'egress vers `pe-ocr-service` sur le port 5000 |
| `allow-egress-otel-to-tempo` | Autorise l'egress du pod `opentelemetry-collector` vers `pe-observability` sur le port 4317 (OTLP gRPC) |

### pe-audit-service

Fichier : `apps/audit-service/k8s/templates/network-policy.yaml`

| NetworkPolicy | Effet |
|---------------|-------|
| `default-deny-ingress` | Bloque tout ingress |
| `allow-from-boutique` | Autorise l'ingress depuis `pe-boutique-prod` et `pe-boutique-dev` |
| `allow-prometheus-scraping` | Autorise l'ingress depuis `pe-observability` |
| `allow-internal-postgres` | Autorise PostgreSQL a recevoir les connexions des pods `audit-service` |

### pe-ocr-service

Fichier : `apps/ocr-service/k8s/templates/network-policy.yaml`

| NetworkPolicy | Effet |
|---------------|-------|
| `default-deny-ingress` | Bloque tout ingress |
| `allow-from-boutique` | Autorise l'ingress depuis `pe-boutique-prod` et `pe-boutique-dev` |
| `allow-prometheus-scraping` | Autorise l'ingress depuis `pe-observability` |

---

## Developpement local

```bash
# Tests unitaires
cd apps/ocr-service/src && pip install -r requirements.txt pytest && pytest tests/
cd apps/audit-service/src && pip install -r requirements.txt pytest && pytest tests/

# Cluster local k3d
bash scripts/setup_k3d.sh
```

---

## Cluster Infomaniak

Cluster managed Kubernetes 1.35 sur Infomaniak Public Cloud (offre Shared), 3 workers, CNI Cilium, CSI Cinder, OpenStack CCM. Deploye en parallele du homelab pour reduire la dependance materielle. Context kubectl : `infomaniak-homelab`.

### Architecture (cluster Infomaniak)

```mermaid
graph LR
    USER([Utilisateur]) -->|*-infomaniak.mehdi-jouhari.fr| CF["Cloudflare Tunnel<br/>infomaniak-k8s"]
    CF -->|HTTPS proxied| CLOUDFLARED[cloudflared 2 pods]
    CLOUDFLARED -->|HTTP| TRAEFIK[Traefik ClusterIP]
    TRAEFIK -->|Ingress| ARGO[ArgoCD]
    TRAEFIK -->|Ingress| VAULT[Vault HA Raft 3 pods]
    TRAEFIK -->|Ingress| HARBOR[Harbor pe-harbor]
    TRAEFIK -->|Ingress| KC[Keycloak + DB]
    TRAEFIK -->|Ingress| GRAF[Grafana]
    TRAEFIK -->|Ingress| BOUTIQUE_DEV[boutique-dev frontend]
    TRAEFIK -->|Ingress| OAUTH[oauth2-proxy prod]

    OAUTH -->|OIDC| KC
    OAUTH -->|upstream| BOUTIQUE_PROD[boutique-prod frontend]

    ARGO -->|GitOps deploy| BOUTIQUE_DEV
    ARGO -->|GitOps deploy| BOUTIQUE_PROD

    VAULT -->|transit seal| VAULT_HOMELAB[Vault homelab<br/>auto-unseal]
    ESO[External Secrets Operator] -->|kubernetes auth| VAULT
    ESO -->|K8s Secret materialization| AUDIT[audit-service]
    ESO -->|K8s Secret| OAUTH
    ESO -->|K8s Secret| KC
    ESO -->|K8s Secret| GRAF
    ESO -->|K8s Secret| HARBOR
```

### Stack Infomaniak

| Composant | Detail |
|-----------|--------|
| Traefik | Ingress Controller, Service `ClusterIP` (pas d'IP publique) |
| Cloudflare Tunnel `infomaniak-k8s` | 2 pods `cloudflared`, config managee par API (`config_src: cloudflare`), 8 hostnames |
| ArgoCD v3.4.2 | non-HA, ns `argocd`, mode `--insecure` derriere Traefik |
| Vault HA Raft | 1.18.3, 3 replicas, PVCs Cinder 10 Gi, **auto-unseal via transit homelab** |
| external-secrets-operator | chart 2.5.0, ClusterSecretStore `vault-backend` + alias `vault` |
| Harbor `pe-harbor` | chart `harbor/harbor`, project `m2_projet_etude` public, robot `gitlab-ci` pour CI |
| Keycloak | quay.io/keycloak:26.0.0 + Postgres 15, realm `boutique` + client `boutique-frontend` + user `demo` |
| GitLab runner | chart `gitlab-runner` 0.73.2, token periodique synchronise depuis Vault |
| Observability | kube-prometheus-stack + Loki + Tempo (sous-chart Helm) |

### Differences vs homelab

| Point | Homelab | Infomaniak |
|-------|---------|------------|
| Cluster | k3s 2 noeuds | Managed 3 workers k8s 1.35 |
| Ingress | haproxy (Harbor) + Traefik | Traefik partout |
| Exposition publique | `cloudflare-operator` + `TunnelBinding` | Ingress Traefik + config tunnel via API CF |
| Vault | mono-node Shamir | HA Raft 3-replicas + auto-unseal transit |
| Secrets app | Vault Agent Injector (`vault.hashicorp.com/agent-inject`) pour audit-service | ESO uniquement (audit-service `secretRef.enabled=true`) |
| Image registry interne | `harbor-core.harbor.svc.cluster.local` | `pe-harbor-core.harbor.svc.cluster.local` |
| Auth admin Keycloak/Grafana/Harbor | hardcode (`admin/admin`) | Vault → ExternalSecret → existingSecret |
| Strategy Deployments avec PVC RWO | RollingUpdate (Longhorn RWX) | **Recreate** (Cinder RWO, `ignoreDifferences` Argo) |

### Variables CI/CD specifiques Infomaniak

Quand le pipeline tourne sur le runner Infomaniak, ces variables overrident celles du `.gitlab-ci.yml` :

| Variable | Valeur Infomaniak |
|----------|-------------------|
| `HARBOR_USER` | `robot$gitlab-ci` |
| `HARBOR_PASSWORD` | secret robot Harbor Infomaniak (`secret/harbor-ci` dans Vault) |
| `HARBOR_REGISTRY_INTERNAL` | `pe-harbor-core.harbor.svc.cluster.local` |

### Bootstrap Infomaniak (resume)

1. ArgoCD installe via Helm dans `argocd`
2. Vault installe + init Shamir + auto-unseal transit configure depuis le Vault homelab
3. ESO installe via Helm dans `external-secrets`
4. Vault peuple : `secret/{keycloak-db,keycloak-admin,oauth2-proxy-{dev,prod},oauth2-proxy,audit-service,grafana-admin,harbor-admin,harbor-ci,gitlab-runner}`
5. `kubectl apply -f clusters/infomaniak/app-of-apps.yaml` → ArgoCD prend la suite
6. Realm Keycloak `boutique` + client `boutique-frontend` + user `demo` crees via l'API admin
7. CI GitLab declenchee → runner Infomaniak build + push sur Harbor Infomaniak → ArgoCD redeploy avec `pullPolicy: Always`

### Hostnames Cloudflare Tunnel Infomaniak

```
argocd-infomaniak.mehdi-jouhari.fr        → ArgoCD UI
vault-infomaniak.mehdi-jouhari.fr         → Vault UI
grafana-infomaniak.mehdi-jouhari.fr       → Grafana
harbor-infomaniak.mehdi-jouhari.fr        → Harbor UI + registry public
keycloak-infomaniak.mehdi-jouhari.fr      → Keycloak (realm boutique)
boutique-dev-infomaniak.mehdi-jouhari.fr  → Online Boutique dev (direct)
boutique-infomaniak.mehdi-jouhari.fr      → Online Boutique prod (oauth2-proxy)
infomaniak.mehdi-jouhari.fr               → catch-all test (404 par defaut)
```
