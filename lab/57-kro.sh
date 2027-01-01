#!/usr/bin/env bash
# Section 57 (Q285-Q286) : kro compose la meme WebApplication que Crossplane.
source "$(dirname "$0")/commun.sh"
journal q285-q286-kro.txt
KRO_VERSION=0.11.0
C=k3d-kro

installer_k3d; docker network create lab >/dev/null 2>&1 || true
creer_cluster kro; construire_images
k3d image import devsecops-portfolio:1.0 devsecops-api:1.0 -c kro >/dev/null

titre "Q285 : installation de kro $KRO_VERSION (droits minimaux)"
helm install kro oci://registry.k8s.io/kro/charts/kro -n kro-system --create-namespace \
  --version "$KRO_VERSION" --set rbac.mode=aggregation --wait --timeout 5m >/dev/null
kubectl apply -f k8s/kro/rbac.yaml
montre kubectl -n kro-system get pods

titre "Q286 : ResourceGraphDefinition"
kubectl apply -f k8s/kro/rgd-webapplication.yaml
kubectl wait --for=jsonpath='{.status.state}'=Active rgd/webapplication --timeout=180s \
  || { kubectl describe rgd webapplication | tail -40; exit 1; }
montre kubectl get rgd
attends 60 kubectl get webapplications.kro.run

titre "Q286 : instance WebApplication"
kubectl apply -f k8s/kro/exemple-webapplication.yaml
attends 180 kubectl get namespace portfolio-dev
secret_db $C portfolio-dev webapp-db
kubectl wait --for=condition=Ready webapplications.kro.run/portfolio --timeout=420s \
  || { kubectl describe webapplications.kro.run portfolio | tail -40; exit 1; }
montre kubectl get webapplications.kro.run -o wide
montre kubectl -n portfolio-dev get deployments,services,ingress,configmap/webapp-config
attends 120 sante $C portfolio-dev
sante $C portfolio-dev

titre "Un seul champ change : replicas 1 -> 2"
kubectl patch webapplications.kro.run portfolio --type merge -p '{"spec":{"replicas":2}}'
deux() { [ "$(kubectl -n portfolio-dev get deployment api -o jsonpath='{.status.readyReplicas}')" = 2 ]; }
attends 180 deux
montre kubectl -n portfolio-dev get deployments
titre "SUCCES section 57"
