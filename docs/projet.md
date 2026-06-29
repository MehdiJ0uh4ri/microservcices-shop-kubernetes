Tu es un assistant DevOps/SRE. Je dois réaliser un projet d’étude (32h) sur une application multi-services déployée sur Kubernetes EN LOCAL UNIQUEMENT (pas de cloud). 

POINT DE DÉPART OBLIGATOIRE
- Application de base : Google Online Boutique (microservices-demo)
  https://github.com/GoogleCloudPlatform/microservices-demo

CONTRAINTE MAJEURE
- Aucun cloud : tout doit fonctionner sur nos PC via Kubernetes local (k3d recommandé, sinon kind/minikube).
- Tout doit être reproductible (scripts/Makefile).
- On veut une approche GitOps avec Argo CD.

OBJECTIFS DU PROJET (à couvrir)
1) Déploiement local Kubernetes : k3d + ingress + storage + registry locale
2) Repo git commun + CI
3) Ajouts DevOps : sécurité CI (SAST/DAST/scan images), env dev/prod, secrets (Vault), monitoring/alerting, sauvegarde/restauration
4) Ajout de microservices fonctionnels (OCR Tesseract obligatoire)
5) Déploiement GitOps via Argo CD (OBLIGATOIRE)
6) Soutenance 15-20 min : point de départ + fonctionnalités ajoutées (cas d’usage, maintenabilité, coûts locaux) + améliorations

ARCHITECTURE LOCAL K8S (demandé)
- Kubernetes local: k3d (cluster: projet-etude)
- Ingress: nginx-ingress (ou Traefik)
- Registry locale: k3d registry (ou docker registry)
- Stockage local: local-path-provisioner ou hostPath (expliquer)
- Namespaces:
  - `argocd` pour Argo CD
  - `observability` pour monitoring
  - `vault` pour Vault
  - `boutique-dev` et `boutique-prod` pour les environnements applicatifs

GITOPS / ARGO CD (OBLIGATOIRE)
A) Installation
- Décrire les commandes (kubectl/helm) pour installer Argo CD en local dans namespace `argocd`
- Exposer l’UI (port-forward ou Ingress) et documenter le login

B) Modèle GitOps
- Utiliser un dossier `clusters/local/` qui contient tout ce qui est “bootstrap”:
  - Argo CD Application(s) / App-of-Apps
  - namespaces, ingress, observability, vault (optionnel via argo)
- Utiliser une structure “app-of-apps” :
  - `app-of-apps` gère :
    - `online-boutique-dev`
    - `online-boutique-prod`
    - `observability-stack`
    - `vault-stack`
- Sync policy:
  - Auto-sync pour dev
  - Manuel ou auto avec approvals pour prod (expliquer)
- Stratégie de déploiement:
  - RollingUpdate standard
  - Option canary (si Istio activé) pour `audit-service`

C) Manifests
- Déployer via Kustomize ou Helm :
  - base/ + overlays/dev + overlays/prod
  - Argo CD pointe vers overlays

MICROSERVICES À AJOUTER (IMPORTANT : au moins 2 nouveaux services, dont OCR)
A) `ocr-service` (OBLIGATOIRE)
- Basé sur l’image Docker: jitesoft/tesseract-ocr
- Fournir une API HTTP (wrapper):
  - POST /ocr (multipart file) -> retourne texte JSON
- Déployer avec ressources dédiées (requests/limits), HPA optionnel
- Intégration dans l’app:
  - Ajouter une fonctionnalité visible (ex: “Scan receipt” / “Scan invoice”) qui appelle `ocr-service`

B) `audit-service` (NOUVEAU microservice)
- Traçabilité des actions (checkout, add-to-cart, paiement)
- API:
  - POST /events (type, userId, orderId, timestamp)
  - GET /events?orderId=...
- Stockage: PostgreSQL (recommandé) avec PVC
- Dashboards Grafana + métriques (latence, erreurs, throughput)

C) `notification-service` (optionnel mais recommandé)
- Consomme des events (HTTP ou queue) et “notifie” (log/email simulé)
- Objectif: démontrer résilience/retries/circuit breaker

CI (demandé)
- Pipeline CI (GitHub Actions ou GitLab CI) qui:
  - lint + tests
  - build images Docker des services ajoutés (ocr wrapper + audit + notification)
  - scan SAST (Semgrep) + scan images (Trivy) + (option) SBOM
  - push vers registry locale (ou tag/version)
  - mise à jour des manifests GitOps (tag image) via PR automatique ou commit contrôlé

SÉCURITÉ / DAST (optionnel)
- ZAP baseline sur l’Ingress pour l’environnement dev

SECRETS (demandé)
- Déployer HashiCorp Vault en local (namespace `vault`)
- Injecter secrets dans pods:
  - Vault Agent Injector OU External Secrets Operator
- Interdiction de secrets en clair dans Git
- Stocker au minimum:
  - credentials DB du audit-service
  - tokens internes si besoin
- Décrire la rotation (ex: update secret -> rollout) et la démo

MONITORING / ALERTING (demandé)
- Installer kube-prometheus-stack (namespace `observability`)
- Ajouter alertes:
  - CPU/RAM élevés
  - taux d’erreur HTTP > X%
  - latence p95 > X ms
- Ajouter dashboards:
  - app Online Boutique
  - audit-service / ocr-service

PRI/PCI (demandé)
- Backup/restore local:
  - Velero + MinIO local OU scripts (pg_dump + restore) + PV
- Couvrir au minimum PostgreSQL du audit-service
- Documenter un scénario de démo:
  - suppression pod/namespace -> restore -> validation

SERVICE MESH (optionnel valorisant)
- Ajouter Istio :
  - mTLS
  - traffic shifting canary pour audit-service v2
  - retries/circuit breaking

LIVRABLES ATTENDUS (format)
1) Architecture (diagramme texte + liste services)
2) Procédure complète : bootstrap cluster local + Argo CD + stacks (vault/monitoring)
3) Repo structure + manifests Kustomize/Helm + Argo CD Applications
4) CI YAML complet
5) Scénarios de démo soutenance (5-7 min):
   - Argo CD sync (dev auto)
   - feature OCR (appel POST /ocr)
   - audit visible (dashboard Grafana)
   - secrets via Vault (rotation)
   - backup/restore PostgreSQL

IMPORTANT
- Donne une réponse structurée, actionnable, avec commandes concrètes.
- Ne propose PAS de cloud.
- Mets en avant Argo CD comme mécanisme de CD/GitOps en local.
