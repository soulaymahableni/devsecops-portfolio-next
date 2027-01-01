#!/usr/bin/env bash
# Section 54 (Q271-Q273) : Flux installe dans un cluster de test et deploie le Portfolio.
source "$(dirname "$0")/commun.sh"
journal q271-q272-flux-portfolio.txt
FLUX_VERSION=v2.10.2
BRANCHE="${BRANCHE:-main}"
C=k3d-flux

installer_k3d; docker network create lab >/dev/null 2>&1 || true
creer_cluster flux; construire_images
k3d image import devsecops-portfolio:1.0 devsecops-api:1.0 -c flux >/dev/null

titre "Q271 : installation de Flux $FLUX_VERSION"
kubectl apply -f "https://github.com/fluxcd/flux2/releases/download/$FLUX_VERSION/install.yaml" >/dev/null
kubectl -n flux-system wait --for=condition=Available deployment --all --timeout=300s
montre kubectl -n flux-system get pods

titre "Q272 : Flux deploie le Portfolio (branche $BRANCHE)"
secret_db $C portfolio-flux portfolio-secret
sed "s#branch: main#branch: $BRANCHE#" k8s/flux/portfolio.yaml | kubectl apply -f -
kubectl -n flux-system wait --for=condition=Ready gitrepository/portfolio --timeout=180s
kubectl -n flux-system wait --for=condition=Ready kustomization/portfolio --timeout=420s
montre kubectl -n flux-system get gitrepositories,kustomizations
montre kubectl -n portfolio-flux get deployments,pods
sante $C portfolio-flux

titre "Derive : 3 replicas a la main alors que Git en declare 1"
kubectl -n portfolio-flux scale deployment/api --replicas=3
debut=$SECONDS
corrige() { [ "$(kubectl -n portfolio-flux get deployment api -o jsonpath='{.spec.replicas}')" = 1 ]; }
attends 240 corrige
echo "Flux a remis 1 replica en $((SECONDS - debut)) s (intervalle : 1 min)"
titre "SUCCES section 54"
