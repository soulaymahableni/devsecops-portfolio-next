#!/usr/bin/env bash
# Image API incrementale : part d'une image DEJA publiee (par defaut 1.5) et n'ajoute que
# le code (src) et les paquets @openfeature. Evite de reconstruire toute l'image (apk/npm injoignables).
# usage : api-layer-incr.sh <nouvelle-version> [version-de-base]
set -euo pipefail
export LC_ALL=C
cd "$(dirname "$0")/../api"
VER=${1:?nouvelle version, ex 1.6}
BASE=localhost:8085/portfolio/devsecops-api:${2:-1.5}
IMG=localhost:8085/portfolio/devsecops-api:$VER
test -d node_modules/@openfeature/server-sdk || { echo "lancer d'abord : cd api && npm install"; exit 1; }
CTX=$(mktemp -d); trap 'rm -rf "$CTX"' EXIT
mkdir -p "$CTX/node_modules"
cp -r src package.json package-lock.json "$CTX/"
cp -r node_modules/@openfeature "$CTX/node_modules/@openfeature"
cat > "$CTX/Dockerfile" <<'DF'
ARG BASE
FROM ${BASE}
LABEL org.opencontainers.image.description="API + feature flags OpenFeature (Q248), couche ajoutee sur l'image precedente"
COPY --chown=node:node package.json package-lock.json ./
COPY --chown=node:node src ./src
COPY --chown=node:node node_modules/@openfeature ./node_modules/@openfeature
DF
docker pull -q "$BASE" >/dev/null 2>&1 || true
docker build -q --build-arg BASE="$BASE" -t "$IMG" "$CTX" >/dev/null
echo "== test de l'image :"
docker run --rm --entrypoint node "$IMG" -e "const f=require('./src/features'); f.flagEnabled('disponibilite-freelance').then(v=>console.log('openfeature charge, flag =', v))"
echo "== publication dans Harbor :"
docker push "$IMG" 2>&1 | tail -2
