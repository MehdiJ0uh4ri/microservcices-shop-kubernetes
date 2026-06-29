# Analyse d'Écart & Feuille de Route 🗺️

Cette analyse compare l'état actuel du projet avec les attentes du **Cahier des Charges (M2 DevOps 2025)**.

## 📊 État des Lieux (Analyse d'Écart)

| Catégorie | Attente (Cahier des Charges) | Statut Actuel | Priorité |
| :--- | :--- | :--- | :--- |
| **Orchestration** | Kubernetes (Multi-réplicas, HA) | ✅ k3d, HA (2-3 réplicas) | Faible |
| **CI/CD** | GitLab CI + ArgoCD (GitOps) | 🏗️ ArgoCD OK, CI locale | Moyenne |
| **Observabilité** | Métriques (Prometheus/Grafana) | ✅ Installé & Configuré | Faible |
| **Observabilité** | Logs (Loki / ELK / OpenSearch) | ❌ **Absent** | **Haute** |
| **Observabilité** | Traces (Jaeger) | ❌ **Absent** | Moyenne |
| **Sécurité / Auth** | **Keycloak (IAM / OIDC)** | ❌ **Absent** | **Haute** |
| **Sécurité** | Gestion des Secrets (Vault) | ✅ Installé & Intégré | Faible |
| **Sécurité** | Scans (Trivy), RBAC, TLS | ⚠️ Partiel (Scans OK) | Moyenne |
| **Stockage** | MinIO (S3 compatible) | ❌ **Absent** | Moyenne |
| **Résilience** | Sauvegardes, PRA/PCA | ❌ **Absent** | **Haute** |
| **Innovation** | Chaos Engineering, Green IT | ❌ **Absent** | Moyenne |

---

## 🚀 Plan d'Action (Roadmap)

Pour atteindre l'excellence et valider tous les points du projet, voici les prochaines étapes suggérées :

### Étape 1 : Observabilité Totale (Quick Wins)
- [ ] **Loki** : Installer la pile Loki pour centraliser les logs dans Grafana.
- [ ] **Collecte des logs** : Configurer Promtail/Fluentd pour envoyer les logs des pods boutique.
- [ ] **Alerting** : Configurer des AlertManager pour les seuils critiques.

### Étape 2 : Sécurité & Persistance (Industrialisation)
- [ ] **RBAC** : Définir des Roles/RoleBindings stricts pour les services.
- [ ] **TLS Interne** : Sécuriser les communications inter-services (ou au moins Ingress -> Frontend).
- [ ] **MinIO** : Installer MinIO pour servir de stockage S3 local (sauvegardes, images).

### Étape 3 : Résilience & Automatisation
- [ ] **Velero** : Mettre en place des sauvegardes automatisées sur MinIO.
- [ ] **Plan de Reprise (PRA)** : Documenter la procédure de restauration.
- [ ] **Terraform/Ansible** : Formaliser la création du cluster et la configuration initiale de l'hôte.

### Étape 4 : Innovation (Le "Plus" pédagogique)
- [ ] **Chaos Engineering** : Utiliser *Chaos Mesh* ou un script pour simuler des pannes de Pods.
- [ ] **Green IT** : Ajouter un dashboard Grafana sur la consommation CPU/RAM (Kepler ?).

---

**Est-ce que cette priorité vous convient ?** Je recommande de commencer par **Loki** pour avoir enfin les logs dans Grafana.
