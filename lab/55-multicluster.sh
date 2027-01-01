#!/usr/bin/env bash
# Section 55 (Q274-Q277) : deux clusters K3s, Argo CD ApplicationSet, puis Karmada.
source "$(dirname "$0")/commun.sh"
journal q274-q277-multicluster.txt
ARGOCD_VERSION=v3.6.7
KARMADA_VERSION=v1.20.0
BRANCHE="${BRANCHE:-main}"
A=k3d-cluster-a; B=k3d-cluster-b
TMP=$(mktemp -d)

titre "Q274 : deux clusters K3s"
installer_k3d; docker network create lab >/dev/null 2>&1 || true
creer_cluster cluster-a; creer_cluster cluster-b; construire_images
k3d image import devsecops-portfolio:1.0 devsecops-api:1.0 -c cluster-a -c cluster-b >/dev/null
montre kubectl --context $A get nodes -o wide
montre kubectl --context $B get nodes -o wide

# Acces par l'IP Docker : joignable depuis la machine ET depuis les pods de l'autre cluster
for n in cluster-a cluster-b; do
  k3d kubeconfig get $n | sed "s#server: .*#server: https://$(ip_cluster $n):6443#" > "$TMP/$n.yaml"
  attends 60 kubectl --kubeconfig "$TMP/$n.yaml" get nodes
done

titre "Q275-Q276 : Argo CD $ARGOCD_VERSION dans cluster-a, ApplicationSet vers les deux clusters"
kubectl --context $A create namespace argocd
kubectl --context $A apply -n argocd --server-side --force-conflicts \
  -f "https://raw.githubusercontent.com/argoproj/argo-cd/$ARGOCD_VERSION/manifests/install.yaml" >/dev/null
kubectl --context $A -n argocd scale deployment argocd-dex-server argocd-notifications-controller --replicas=0 >/dev/null
kubectl --context $A -n argocd rollout status deployment/argocd-repo-server --timeout=300s
kubectl --context $A -n argocd rollout status deployment/argocd-applicationset-controller --timeout=300s
kubectl --context $A -n argocd rollout status statefulset/argocd-application-controller --timeout=300s

secret_db $A portfolio-multi portfolio-secret
secret_db $B portfolio-multi portfolio-secret

# Enregistrement declaratif des clusters (les identifiants restent dans le cluster, jamais dans Git)
champ() { kubectl config view --kubeconfig "$TMP/cluster-b.yaml" --raw -o jsonpath="$1"; }
jq -n --arg ca "$(champ '{.clusters[0].cluster.certificate-authority-data}')" \
      --arg cert "$(champ '{.users[0].user.client-certificate-data}')" \
      --arg key "$(champ '{.users[0].user.client-key-data}')" \
      '{tlsClientConfig:{caData:$ca,certData:$cert,keyData:$key}}' > "$TMP/config-b.json"
echo '{"tlsClientConfig":{"insecure":false}}' > "$TMP/config-a.json"
enregistrer() {
  kubectl --context $A -n argocd create secret generic "$1" --from-literal=name="$1" --from-literal=server="$2" --from-file=config="$3" >/dev/null
  kubectl --context $A -n argocd label secret "$1" argocd.argoproj.io/secret-type=cluster lab=multicluster >/dev/null
}
enregistrer cluster-a https://kubernetes.default.svc "$TMP/config-a.json"
enregistrer cluster-b "https://$(ip_cluster cluster-b):6443" "$TMP/config-b.json"

sed "s#targetRevision: main#targetRevision: $BRANCHE#" k8s/multicluster/applicationset.yaml | kubectl --context $A apply -f -
for n in cluster-a cluster-b; do
  attends 120 kubectl --context $A -n argocd get application "portfolio-$n"
  kubectl --context $A -n argocd wait --for=jsonpath='{.status.health.status}'=Healthy "application/portfolio-$n" --timeout=420s
done
montre kubectl --context $A -n argocd get applications -o wide
for c in $A $B; do
  titre "Portfolio sur $c"
  montre kubectl --context $c -n portfolio-multi get pods
  attends 120 sante $c portfolio-multi
  sante $c portfolio-multi
done

titre "Q277 : Karmada $KARMADA_VERSION"
curl -fsSL --retry 5 "https://github.com/karmada-io/karmada/releases/download/$KARMADA_VERSION/karmadactl-linux-amd64.tgz" | tar -xz -C "$OUTILS" karmadactl
karmadactl init --kubeconfig "$TMP/cluster-a.yaml" --etcd-storage-mode emptyDir \
  --karmada-data "$TMP/karmada" --karmada-pki "$TMP/karmada/pki" > "$TMP/karmada-init.log" 2>&1 || { tail -40 "$TMP/karmada-init.log"; exit 1; }
K="$TMP/karmada/karmada-apiserver.config"
for n in cluster-a cluster-b; do
  karmadactl --kubeconfig "$K" join $n --cluster-kubeconfig "$TMP/$n.yaml" --cluster-context "k3d-$n"
done
kubectl --kubeconfig "$K" wait --for=condition=Ready cluster/cluster-a cluster/cluster-b --timeout=240s
montre kubectl --kubeconfig "$K" get clusters

kubectl --kubeconfig "$K" apply -f k8s/multicluster/karmada-demo.yaml
repartis() { # <replicas attendus par cluster>
  local c; for c in $A $B; do
    [ "$(kubectl --context $c -n default get deployment demo-karmada -o jsonpath='{.status.readyReplicas}')" = "$1" ] || return 1
  done
}
attends 240 repartis 2
echo "4 replicas declares UNE fois dans Karmada, repartis en 2 + 2 :"
montre kubectl --context $A -n default get deployment demo-karmada
montre kubectl --context $B -n default get deployment demo-karmada
kubectl --kubeconfig "$K" scale deployment/demo-karmada --replicas=6
attends 180 repartis 3
echo "Passage a 6 replicas dans Karmada, repartition automatique en 3 + 3 :"
montre kubectl --context $A -n default get deployment demo-karmada
montre kubectl --context $B -n default get deployment demo-karmada
rm -rf "$TMP"
titre "SUCCES section 55"
