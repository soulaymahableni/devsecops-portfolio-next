#!/usr/bin/env bash
# Fonctions communes aux laboratoires de l'activite 10 (clusters K3s jetables avec k3d).
# Utilise par .github/workflows/lab-activite10.yml ; marche aussi sur un PC avec Docker et assez de RAM.
set -euo pipefail

K3D_VERSION=v5.9.0
RACINE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
RESULTATS="$RACINE/docs/resultats"
OUTILS="${RUNNER_TEMP:-/tmp}/outils-lab"
mkdir -p "$RESULTATS" "$OUTILS"
export PATH="$OUTILS:$PATH"
cd "$RACINE"

# Tout ce que le script affiche va aussi dans le fichier de resultats.
journal() {
  exec > >(tee "$RESULTATS/$1") 2>&1
  echo "Execution reelle du $(date -u '+%Y-%m-%d %H:%M UTC') sur $(nproc) CPU et $(free -g | awk '/Mem:/{print $2}') Go de RAM"
  [ -z "${GITHUB_RUN_ID:-}" ] || echo "Preuve : https://github.com/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID"
}
titre() { printf '\n== %s\n' "$*"; }
montre() { echo "\$ $*"; "$@"; }

# attends <secondes> <commande...> : repete la commande jusqu'a ce qu'elle reussisse
attends() {
  local limite=$((SECONDS + $1)); shift
  until "$@" >/dev/null 2>&1; do
    if [ "$SECONDS" -ge "$limite" ]; then echo "ECHEC : delai depasse pour : $*"; return 1; fi
    sleep 3
  done
}

installer_k3d() {
  command -v k3d >/dev/null && return 0
  curl -fsSL --retry 5 -o "$OUTILS/k3d" "https://github.com/k3d-io/k3d/releases/download/$K3D_VERSION/k3d-linux-amd64"
  chmod +x "$OUTILS/k3d"
}

construire_images() {
  docker build -q -t devsecops-portfolio:1.0 . >/dev/null
  docker build -q -t devsecops-api:1.0 ./api >/dev/null
}

# creer_cluster <nom> : un cluster K3s d'un noeud, sur le reseau Docker « lab »
creer_cluster() { k3d cluster create "$1" --network lab --no-lb --timeout 180s >/dev/null; }

ip_cluster() { docker inspect -f '{{(index .NetworkSettings.Networks "lab").IPAddress}}' "k3d-$1-server-0"; }

# secret_db <contexte> <namespace> <nom> : mot de passe aleatoire, jamais ecrit dans Git ni affiche
secret_db() {
  kubectl --context "$1" create namespace "$2" --dry-run=client -o yaml | kubectl --context "$1" apply -f - >/dev/null
  kubectl --context "$1" -n "$2" create secret generic "$3" --from-literal=POSTGRES_PASSWORD="$(openssl rand -hex 16)" >/dev/null
}

# sante <contexte> <namespace> : appelle l'API et le frontend a travers le serveur Kubernetes
sante() {
  local api page
  api=$(kubectl --context "$1" get --raw "/api/v1/namespaces/$2/services/api:4000/proxy/api/health") || return 1
  page=$(kubectl --context "$1" get --raw "/api/v1/namespaces/$2/services/frontend:3000/proxy/") || return 1
  echo "API      : $api"
  echo "Frontend : $(grep -o '<title>[^<]*</title>' <<<"$page")"
}

# En cas d'echec, affiche de quoi comprendre
diagnostic() {
  local code=$?
  [ "$code" -eq 0 ] && return 0
  echo; echo "== DIAGNOSTIC (code $code)"
  for c in $(kubectl config get-contexts -o name 2>/dev/null); do
    echo "-- $c"; kubectl --context "$c" get pods -A || true
    kubectl --context "$c" get events -A --field-selector type=Warning --sort-by=.lastTimestamp 2>/dev/null | tail -25 || true
  done
  return "$code"
}
trap diagnostic EXIT
