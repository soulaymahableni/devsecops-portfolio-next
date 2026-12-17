# Post-mortem : API de `portfolio-dev` en échec de démarrage (incident volontaire)

**Date** : 16 décembre 2026 (heures en UTC, la France est à UTC+1) · **Environnement** : `portfolio-dev` · **Nature** : incident provoqué volontairement pour l'exercice Q307 à Q311.

## 1. Incident
Une promotion vers `dev` a remplacé l'hôte de la base de données de l'API (`POSTGRES_HOST`) par une valeur inexistante. Le nouveau pod de l'API s'est arrêté en boucle au démarrage (`CrashLoopBackOff`) et le déploiement est resté bloqué.

## 2. Chronologie (UTC)
| Heure | Événement |
|---|---|
| 19:55:48 | Commit fautif `dc181da` poussé sur la branche `gitops` |
| 19:58:41 | Argo CD déploie : le nouveau pod passe en `Error` |
| 19:59:26 | Alerte `PortfolioApiIndisponible` en `pending` |
| 20:00:07 | Alerte `PortfolioApiIndisponible` en `firing` : **incident détecté** |
| 20:00:49 | Alerte `PortfolioApiRedemarrages` en `firing` |
| ≈ 20:04 | Diagnostic en suivant le runbook `docs/runbooks/api-indisponible.md` (preuves : `docs/resultats/q309-diagnostic.txt`) |
| 20:08:40 | Rollback : `git revert` du commit fautif poussé (`a58c800`) |
| 20:11:29 | Mauvais pod supprimé, alerte `PortfolioApiIndisponible` repassée à `inactive` : **incident résolu** |

## 3. Impact
- **Utilisateurs : aucun.** La mise à jour progressive (rolling update) de Kubernetes a conservé l'ancien pod en service (`1/1 Running`) pendant toute la durée de l'incident ; seul le déploiement était bloqué.
- **Livraison** : l'environnement `dev` n'a pas pu recevoir de nouvelle version pendant environ 15 minutes.
- **Durée de l'incident** : 15 min 41 s (du commit fautif à la résolution), dont 11 min 22 s entre la détection et la résolution.

## 4. Cause
Le commit `dc181da` a ajouté, dans `overlays/dev/kustomization.yaml`, un patch qui forçait `POSTGRES_HOST=postgres-inexistant`. Au démarrage, l'API exécute la migration Prisma et s'arrête sur l'erreur `P1001: Can't reach database server at postgres-inexistant:5432`. La base de données elle-même (`postgres`) fonctionnait normalement. Cause racine : une valeur de configuration non validée a pu être promue sans test de démarrage.

## 5. Détection
L'alerte `PortfolioApiIndisponible` (`k8s/monitoring/alertes-portfolio-api.yaml`, basée sur kube-state-metrics, lien vers le runbook dans l'annotation) a déclenché 4 min 19 s après le commit : environ 3 minutes d'attente avant qu'Argo CD ne récupère le changement, puis 1 minute de condition `for`. Elle est visible dans Alertmanager (capture `docs/captures/activite10/q308-alerte-firing.png`).

## 6. Résolution
Rollback conforme au runbook : `git revert` du commit de promotion sur la branche `gitops` ; Argo CD a redéployé la configuration saine. Aucune action manuelle sur le cluster.

## 7. Actions préventives
| Action | Statut |
|---|---|
| Alerte dédiée à l'API du Portfolio, avec lien vers le runbook | fait |
| Runbook suivi et validé lors de cet exercice | fait |
| Vérifier en CI le rendu Kustomize de `gitops` avant toute promotion (hôte de base de données attendu) | à faire |
| Test de démarrage (smoke test) avant promotion d'un environnement à l'autre | à faire |
| Utiliser Argo Rollouts avec analyse automatique pour l'API (déjà en place pour `api-bluegreen`) | à faire |
| Réduire le délai de détection (webhook Argo CD au lieu de l'interrogation de 3 minutes) | à faire |
