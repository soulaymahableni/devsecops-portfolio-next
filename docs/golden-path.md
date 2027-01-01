# Golden Path : mettre un nouveau service en production (Q291)

Le chemin recommandé, du besoin au service supervisé. Le suivre est le choix le plus simple ; s'en écarter reste possible, mais l'équipe assume alors la maintenance.

| Étape | Ce que fait le développeur | Ce que la plateforme garantit |
|---|---|---|
| 1. Créer | Remplit le formulaire « Nouveau service » dans Backstage | Dépôt Git, Dockerfile, CI, manifestes et alerte générés |
| 2. Coder | Ouvre une Pull Request | Tests et scan Trivy obligatoires avant la fusion |
| 3. Publier | Fusionne dans `main` | Image construite et publiée avec le SHA du commit |
| 4. Déployer | Change la version dans Git | Argo CD ou Flux applique, corrige les dérives, permet le rollback par `git revert` |
| 5. Exploiter | Suit ses alertes et son runbook | Métriques, journaux, alertes |

**Règles incluses par défaut :** conteneur non root, système de fichiers en lecture seule, requests et limits, sondes de santé, 2 replicas, aucun secret dans Git.

**Critère de réussite :** un nouveau service est déployé et supervisé sans écrire de YAML à la main.
