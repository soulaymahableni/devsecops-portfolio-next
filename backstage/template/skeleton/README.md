# ${{ values.name }}

${{ values.description }}

Service créé depuis le Golden Path. Responsable : `${{ values.owner }}`.

- Lancer : `node server.js` puis `curl localhost:8080/health`
- Tester : `node --test`
- Déployer : `kubectl apply -k k8s/` (l'image est publiée par la CI sur `ghcr.io`)
- Superviser : métriques sur `/metrics`, alerte dans `k8s/alerte.yaml`
