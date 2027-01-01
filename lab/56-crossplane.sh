#!/usr/bin/env bash
# Section 56 (Q278-Q283) : Crossplane, WebApplication complete et bucket S3 dans Floci.
source "$(dirname "$0")/commun.sh"
journal q278-q283-crossplane.txt
CROSSPLANE_VERSION=2.5.0
C=k3d-crossplane
FLOCI=floci/floci@sha256:5ee85db604c4aa74ac76e07ea5cc83086f37bb472bf3dbb97e34019e48efae9c

installer_k3d; docker network create lab >/dev/null 2>&1 || true
creer_cluster crossplane; construire_images
k3d image import devsecops-portfolio:1.0 devsecops-api:1.0 -c crossplane >/dev/null

titre "Q278-Q279 : Crossplane $CROSSPLANE_VERSION et ses CRD"
helm repo add crossplane-stable https://charts.crossplane.io/stable >/dev/null
helm install crossplane crossplane-stable/crossplane -n crossplane-system --create-namespace \
  --version "$CROSSPLANE_VERSION" -f k8s/crossplane/values.yaml --wait --timeout 5m >/dev/null
echo '$ kubectl get crd | grep crossplane.io'; kubectl get crd | grep crossplane.io

titre "Q281-Q283 : XRD, Composition et WebApplication"
kubectl apply -f k8s/crossplane/rbac.yaml -f k8s/crossplane/function.yaml
kubectl wait --for=condition=Healthy function --all --timeout=300s
kubectl apply -f k8s/crossplane/xrd-webapplication.yaml
kubectl wait --for=condition=Established xrd/webapplications.platform.example.org --timeout=120s
kubectl apply -f k8s/crossplane/composition-webapplication.yaml
attends 60 kubectl get webapplications
kubectl apply -f k8s/crossplane/exemple-webapplication.yaml
attends 180 kubectl get namespace portfolio-dev
secret_db $C portfolio-dev webapp-db
kubectl wait --for=condition=Ready webapplication/portfolio --timeout=420s
montre cat k8s/crossplane/exemple-webapplication.yaml
montre kubectl get webapplications
montre kubectl -n portfolio-dev get deployments,services,ingress,configmaps
attends 120 sante $C portfolio-dev
sante $C portfolio-dev

titre "Q280 : fournisseur AWS vers Floci et premiere Managed Resource"
docker run -d --name floci --network lab "$FLOCI" >/dev/null
IP=$(docker inspect -f '{{(index .NetworkSettings.Networks "lab").IPAddress}}' floci)
attends 90 curl -sf "http://$IP:4566/_floci/health"
kubectl -n crossplane-system create secret generic floci-creds \
  --from-literal=creds=$'[default]\naws_access_key_id = test\naws_secret_access_key = test\n' >/dev/null
kubectl apply -f k8s/crossplane/provider-aws-s3.yaml
kubectl wait --for=condition=Healthy provider/crossplane-contrib-provider-aws-s3 --timeout=420s
attends 180 kubectl get crd buckets.s3.aws.m.upbound.io clusterproviderconfigs.aws.m.upbound.io
montre kubectl get providers
sed "s/FLOCI_IP/$IP/" k8s/crossplane/dns-floci.yaml | kubectl apply -f -
kubectl -n kube-system rollout restart deployment/coredns
kubectl -n kube-system rollout status deployment/coredns --timeout=120s
kubectl apply -f k8s/crossplane/bucket-floci.yaml
kubectl -n default wait --for=condition=Ready buckets.s3.aws.m.upbound.io/portfolio-crossplane --timeout=300s \
  || { kubectl -n default describe buckets.s3.aws.m.upbound.io/portfolio-crossplane | tail -30; exit 1; }
montre kubectl get managed -A
echo '$ aws s3 ls (dans Floci)'
AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=us-east-1 aws --endpoint-url "http://$IP:4566" s3 ls
titre "SUCCES section 56"
