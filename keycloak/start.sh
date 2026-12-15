#!/usr/bin/env bash
# Q257-Q258 : demarre Keycloak (mode dev) avec le realm portfolio. Le mot de passe de demonstration
# est saisi ici et n'est ecrit dans aucun fichier du depot.
set -euo pipefail
cd "$(dirname "$0")"
VER=""
for v in 26.6 26.0; do docker image inspect "quay.io/keycloak/keycloak:$v" >/dev/null 2>&1 && VER=$v && break; done
test -n "$VER" || { echo "image Keycloak absente : attendre la fin du telechargement"; exit 1; }
read -rsp "Mot de passe de demonstration (lettres et chiffres, 8 caracteres minimum) : " PW; echo
[[ "$PW" =~ ^[A-Za-z0-9]{8,}$ ]] || { echo "mot de passe non valide"; exit 1; }
TMP=$(mktemp -d); chmod 755 "$TMP"
sed "s/__MOT_DE_PASSE_LAB__/$PW/g" portfolio-realm.json > "$TMP/portfolio-realm.json"; chmod 644 "$TMP/portfolio-realm.json"
docker rm -f keycloak >/dev/null 2>&1 || true
docker run -d --name keycloak --memory 1g -p 8180:8080 \
  -e KC_BOOTSTRAP_ADMIN_USERNAME=admin -e KC_BOOTSTRAP_ADMIN_PASSWORD="$PW" \
  -e KC_HOSTNAME=http://192.168.190.141:8180 -e KC_HOSTNAME_STRICT=false \
  -e JAVA_OPTS_KC_HEAP="-Xms128m -Xmx512m" \
  -v "$TMP:/opt/keycloak/data/import:ro" \
  "quay.io/keycloak/keycloak:$VER" start-dev --import-realm
unset PW
echo "Keycloak $VER demarre (1 a 2 minutes) : http://192.168.190.141:8180"
