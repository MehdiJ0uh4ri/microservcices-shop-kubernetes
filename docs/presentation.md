# Projet Etude — Présentation End-to-End

## 1. Contexte et objectifs

Ce projet est une plateforme microservices déployée en local via Kubernetes, enrichie d'une chaîne GitOps, de sécurité des secrets et d'observabilité.

Objectifs principaux couverts par le dépôt :
- Déploiement local Kubernetes avec `k3d`, `helm` et `kustomize`
- GitOps via `Argo CD` avec pattern `App of Apps`
- Environnements `dev` / `prod`
- Ajout de microservices : `ocr-service` et `audit-service`
- Sécurité des secrets via `HashiCorp Vault` et `External Secrets`
- Monitoring et alerting avec `kube-prometheus-stack`, `Grafana`, `Loki`, `Tempo`
- Pipeline CI/CD avec tests, SAST, scan images, build d'images et promotion d'overlay

---

## 2. Structure du dépôt

Arborescence importante :

- `.gitlab-ci.yml` : pipeline CI/CD
- `scripts/setup_k3d.sh` : bootstrap local k3d + registry + namespaces
- `apps/online-boutique/` : application Google Online Boutique étendue
  - `base/` : kustomize base, manifests partagés, OTEL collector
  - `overlays/dev/` : environnement dev
  - `overlays/prod/` : environnement prod
- `apps/audit-service/` : microservice FastAPI + Helm chart Postgres
- `apps/ocr-service/` : microservice FastAPI OCR + Helm chart
- `clusters/local/` : applications Argo CD pour le cluster local
- `clusters/infomaniak/` : bootstrap GitOps pour cluster géré Infomaniak
- `infrastructure/vault/` : chart Vault + External Secrets
- `infrastructure/observability/` : chart observability

---

## 3. Architecture globale

### 3.1. Local-first GitOps

Le déploiement local s'appuie sur :
- `k3d` comme cluster Kubernetes local
- un registry local `k3d registry`
- `Traefik` ou `ingress` intégré pour exposer les services
- `Argo CD` dans le namespace `argocd`
- namespaces séparés : `argocd`, `observability`, `vault`, `boutique-dev`, `boutique-prod`

### 3.2. Application key-value

Services principaux :
- `online-boutique` : application e-commerce Google microservices-demo
- `audit-service` : captation d'événements métier et ingestion de traces OTEL
- `ocr-service` : wrapper OCR Tesseract exposé via API REST

### 3.3. Infrastructure partagée

- `Vault` pour les secrets
- `External Secrets Operator` pour intégrer Vault dans Kubernetes
- `Prometheus` / `Grafana` / `Loki` / `Tempo` pour observabilité
- `Harbor` comme registry Docker locale ou distante

---

## 4. Choix technologiques et logique

### 4.1. Kubernetes local avec k3d

Pourquoi ?
- répond à la contrainte « pas de cloud »
- `k3d` permet un cluster léger, reproductible et intégré à Docker
- `scripts/setup_k3d.sh` crée le cluster `projet-etude`, un registry local et les namespaces requis

Points clés :
- `k3d cluster create projet-etude ... --agents 2`
- expose `80` / `443` pour l'ingress local
- `kubectl create namespace argocd|observability|vault|boutique-dev|boutique-prod`

### 4.2. GitOps avec Argo CD

Pattern utilisé : `App of Apps`.

Fichier racine : `clusters/local/app-of-apps.yaml`
- source : `repoURL: https://github.com/MehdiJ0uh4ri/microservcices-shop-kubernetes`
- path : `clusters/local`
- destination : cluster local `argocd`
- `syncPolicy.automated` avec `prune` et `selfHeal`

Applications gérées par Argo CD :
- `clusters/local/boutique-dev.yaml`
- `clusters/local/boutique-prod.yaml`
- `clusters/local/observability.yaml`
- `clusters/local/vault.yaml`
- `clusters/local/audit-service.yaml`
- `clusters/local/ocr-service.yaml`

Pourquoi ce pattern ?
- centralise la gestion des applications Argo CD
- sépare la racine (`app-of-apps`) des environnements spécifiques
- facilite l’ajout d’applications et de namespaces

### 4.3. Environnements dev / prod

`apps/online-boutique/overlays/dev/kustomization.yaml`
- namespace `pe-boutique-dev`
- replicas réduites (1 par service)
- accès direct au frontend
- image tag de démo
- traces activées via `tracing-patches.yaml`

`apps/online-boutique/overlays/prod/kustomization.yaml`
- namespace `pe-boutique-prod`
- ajoute `oauth2-proxy` et `session-proxy`
- accès sécurisé via Keycloak
- même image frontend, mais architecture de sécurité différente

Logique de choix :
- `dev` = rapidité, tests fonctionnels, auto-sync
- `prod` = sécurité, session management, approbation manuelle possible

### 4.4. Audit et observabilité métier

`apps/audit-service/src/app.py`
- expose `/events` pour CRUD d'événements métier
- expose `/v1/traces` pour ingestion OTEL
- stocke dans PostgreSQL
- supporte injection de secret via Vault Agent Injector (`/vault/secrets/db-password`)

`apps/online-boutique/base/otel-collector.yaml`
- reçoit OTLP et Jaeger
- route les traces vers Tempo
- déclenche un pipeline `traces/audit` qui applique un filtre sur les spans CheckoutService/PlaceOrder
- envoie ces spans vers `audit-service` pour enrichir les événements métier

Pourquoi ce choix ?
- démonstration de traçabilité métier
- intégration observabilité -> business data
- architecture d’ingestion basée sur traces, pas seulement logs

### 4.5. OCR Service

`apps/ocr-service/src/app.py`
- wrapper FastAPI sur `pytesseract`
- endpoint `POST /ocr` reçoit une image multipart
- retourne le texte extrait

Dockerfile `apps/ocr-service/src/Dockerfile`
- base `debian:bookworm-slim`
- installe `tesseract-ocr`
- installe l’environnement Python
- expose le service sur `5000`

Pourquoi ce choix ?
- ajout fonctionnel obligatoire du projet
- service métier simple mais réel
- démontre extension du microservice demo

### 4.6. Infrastructure de sécurité des secrets

`infrastructure/vault/`
- chart Helm `vault-stack`
- `vault/secret-store.yaml` et `vault/external-secrets-mapping.yaml`
- `ClusterSecretStore` vers Vault

Audit service
- Helm chart `apps/audit-service/k8s` active `vault.hashicorp.com/agent-inject`
- secrets DB distribués sans stocker de mot de passe en clair dans Git

Pourquoi ?
- répondre à l’exigence « pas de secrets en clair »
- prouver une architecture de secrets centralisée
- démontrer rotation et rollout via Vault/ESO

### 4.7. Observabilité et alerting

`infrastructure/observability/values.yaml`
- `kube-prometheus-stack` configuré pour local
- Grafana exposé via ingress `grafana.mehdi-jouhari.fr`
- Loki et Tempo intégrés
- alertes personnalisées : CrashLoop, PodNotReady, DeploymentReplicaMismatch, mémoire élevée, PVC plein
- support d’une datasource Tempo + Loki

Pourquoi ?
- visibilité complète du cluster et des applications
- alerting automatisé sur dégradations locales
- observabilité métier via traces et logs

### 4.8. CI/CD

Pipeline : `.gitlab-ci.yml`
- stages : `test`, `security`, `build`, `deploy`
- tests unitaires `pytest` pour `ocr-service` et `audit-service`
- SAST : `semgrep scan --config=auto`
- scan image / sécurité statique : `trivy fs`
- build images Docker avec `kaniko`
- push dans registry interne `harbor-core.harbor.svc.cluster.local`
- mise à jour de `apps/online-boutique/overlays/dev/kustomization.yaml` par CI
- promotion manuelle vers `prod` via job `promote-boutique-prod`

Logique métier :
- dev : livraison continue et image tag mise à jour en automatique
- prod : promotion contrôlée pour éviter un déploiement non validé

---

## 5. Déploiement local recommandé

### 5.1. Bootstrap du cluster

```bash
cd /workspace/m2_projet_etude
bash scripts/setup_k3d.sh
```

Ce script :
- vérifie `k3d`
- crée un registry local nommé `registry.localhost` sur le port `5000`
- crée le cluster `projet-etude`
- crée les namespaces `argocd`, `observability`, `vault`, `boutique-dev`, `boutique-prod`

### 5.2. Installer Argo CD

Commande typique :

```bash
helm repo add argo https://argoproj.github.io/argo-helm
helm repo update
helm install argocd argo/argo-cd -n argocd --create-namespace
```

Exposer l’UI Argo CD :

```bash
kubectl port-forward svc/argocd-server -n argocd 8080:443
```

Login Argo CD :
- utilisateur : `admin`
- mot de passe : `kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d`

### 5.3. Démarrer la synchrhonisation GitOps

```bash
kubectl apply -f clusters/local/app-of-apps.yaml
```

Argo CD crée et synchronise alors :
- `boutique-dev`
- `boutique-prod`
- `observability`
- `vault`
- `audit-service`
- `ocr-service`

### 5.4. Validation

- `kubectl get all -n boutique-dev`
- `kubectl get all -n boutique-prod`
- `kubectl get all -n observability`
- `kubectl get all -n vault`

> En local, l’environnement `dev` est le plus rapide à valider.

---

## 6. Services et flux métier

### 6.1. Online Boutique

`apps/online-boutique/` reprend le demo Google microservices et l’enrichit :
- `dev` : accès direct au frontend
- `prod` : ajout d’un proxy OAuth2 Keycloak
- `base` : patches de stabilité, collector OTEL, réseaux

Le frontend est personnalisé dans `apps/online-boutique/frontend/Dockerfile`.

### 6.2. Audit Service

`apps/audit-service/` expose :
- `GET /health`
- `GET /info`
- `POST /events`
- `GET /events?orderId=...`
- `POST /v1/traces`

Ce service :
- stocke les événements dans PostgreSQL
- initialise sa table `events` à l’startup
- se connecte au mot de passe DB injecté par Vault

### 6.3. OCR Service

`apps/ocr-service/` expose :
- `GET /health`
- `GET /info`
- `POST /ocr`

Il est conçu pour être appelé par l’application ou un cas d’usage « scan de reçu / facture ».

---

## 7. Sécurité et secrets

### 7.1. Vault + External Secrets

`infrastructure/vault/` contient :
- chart `vault-stack`
- `secret-store.yaml` (ClusterSecretStore)
- `external-secrets-mapping.yaml`

`apps/audit-service/k8s/templates/deployment.yaml`
- annotation `vault.hashicorp.com/agent-inject: "true"`
- injection du secret `db_password`
- monté dans `/vault/secrets/db-password`

### 7.2. Evitement des secrets en clair

- aucun secret de base de données n’est codé en clair dans les manifests Helm
- `audit-service` lit en priorité le fichier Vault
- `External Secrets Operator` est disponible pour les secrets appuyés dans Kubernetes

### 7.3. Approche de rotation

Logique attendue :
- le secret Vault est mis à jour
- l’annotation ou la configuration de Vault Agent reste inchangée
- Argo CD ou le contrôleur Vault redéploie/recharge le pod
- `audit-service` relit la nouvelle valeur au prochain redémarrage

---

## 8. Observabilité

### 8.1. Monitoring

`infrastructure/observability/values.yaml` configure :
- `Grafana` exposé via ingress `grafana.mehdi-jouhari.fr`
- `Prometheus` scrape tous les namespaces d’application
- `Loki` pour les logs
- `Tempo` pour les traces OTEL
- alertes sur :
  - CrashLoopBackOff
  - Pod non prêt
  - Pending trop long
  - décalage réplicas
  - mémoire > 85%
  - PVC > 80%

### 8.2. Traces et métriques métiers

Flux OTEL constructif :
- `online-boutique` envoie traces à `opentelemetry-collector`
- `collector` envoie :
  - `Tempo` (observabilité)
  - `audit-service` via pipeline filtrant `checkoutservice.PlaceOrder`

Ce choix prouve l’architecture « observabilité → action métier ».

---

## 9. CI/CD et promotion

### 9.1. Pipeline GitLab

`.gitlab-ci.yml` orchestre :
- tests `pytest` pour `ocr-service` et `audit-service`
- SAST `semgrep`
- file scan `trivy`
- build d’images avec `kaniko`
- push vers `harbor-core.harbor.svc.cluster.local`
- mise à jour automatique de `apps/online-boutique/overlays/dev/kustomization.yaml`
- promotion manuelle vers prod avec `promote-boutique-prod`

### 9.2. Pourquoi ce modèle ?

- garantit une validation fonctionnelle et sécurité avant build
- sépare déploiement dev et promotion prod
- permet un contrôle par PR/approbation sur prod

---

## 10. Backups et restauration

Le dépôt contient un plan de sauvegarde dans la documentation, mais aucun manifest Velero complet n’est fourni dans le dépôt.

Scénario recommandé :
1. Sauvegarder PostgreSQL `audit-service` avec `pg_dump`
2. Supprimer le pod/namespace en local
3. Restaurer la base depuis le dump
4. Appliquer les manifests Argo CD pour recréer les ressources

Commandes types :

```bash
kubectl exec -n boutique-dev deploy/pe-audit-service-postgresql -- pg_dump -U audituser auditdb > auditdb.dump
kubectl delete ns boutique-dev
kubectl apply -f clusters/local/app-of-apps.yaml
# restaurer depuis le pod postgres après recréation
kubectl exec -n boutique-dev deploy/pe-audit-service-postgresql -- pg_restore -U audituser -d auditdb < auditdb.dump
```

> Pour un projet complet, Velero + MinIO local est la solution la plus robuste à ajouter.

---

## 11. Cas de démo soutenance

1. GitOps local
   - monter le cluster k3d
   - déployer Argo CD
   - appliquer `clusters/local/app-of-apps.yaml`
   - montrer la synchro automatique et l’état `Healthy/Synced`
2. Feature OCR
   - appeler `POST /ocr` sur `ocr-service`
   - montrer le texte extrait
3. Audit métier
   - générer un checkout dans Online Boutique
   - vérifier `audit-service` `/events`
   - montrer le pipeline OTEL + trace
4. Secrets Vault
   - expliquer la configuration `vault.hashicorp.com/agent-inject`
   - valider que `DB_PASSWORD` n’est pas stocké en clair
5. Monitoring
   - ouvrir Grafana
   - vérifier alertes et dashboards
6. Promotion prod
   - montrer la différence `dev` / `prod`
   - expliquer le job `promote-boutique-prod`

---

## 12. Bilan des concepts clés

- **Reproductibilité** : `k3d` + namespaces + registry locale + Argo CD
- **GitOps** : `clusters/local/app-of-apps.yaml` centralise le déploiement
- **Sécurité** : Vault + External Secrets, pas de secret en clair
- **Observabilité métier** : traces OTEL -> audit-service
- **CI sûre** : tests + Semgrep + Trivy + build + tag update
- **Dev/Prod** : `dev` direct, `prod` protégé par OAuth2 / session proxy

## 13. Pistes d’amélioration

- ajouter un vrai backup `Velero + MinIO`
- automatiser la rotation de secrets Vault
- intégrer `notification-service`
- ajouter `Istio` pour traffic shifting/canary
- compléter la documentation de restauration en local

---

## 14. Où trouver quoi

- `clusters/local/app-of-apps.yaml`
- `clusters/local/boutique-dev.yaml`
- `clusters/local/boutique-prod.yaml`
- `clusters/local/observability.yaml`
- `clusters/local/vault.yaml`
- `apps/audit-service/k8s/` et `apps/audit-service/src/app.py`
- `apps/ocr-service/k8s/` et `apps/ocr-service/src/app.py`
- `apps/online-boutique/overlays/dev/kustomization.yaml`
- `apps/online-boutique/overlays/prod/kustomization.yaml`
- `.gitlab-ci.yml`
- `scripts/setup_k3d.sh`
- `infrastructure/observability/values.yaml`
- `infrastructure/vault/secret-store.yaml`
