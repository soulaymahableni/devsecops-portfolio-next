#!/usr/bin/env bash
# Q259 : obtient un jeton d'acces pour un utilisateur du realm (mot de passe saisi, jamais affiche).
# usage : TOKEN=$(keycloak/token.sh alice)
set -euo pipefail
read -rsp "Mot de passe de $1 : " PW < /dev/tty; echo >&2
curl -s -X POST "http://127.0.0.1:8180/realms/portfolio/protocol/openid-connect/token" \
  -d client_id=portfolio-frontend -d grant_type=password -d username="$1" --data-urlencode password="$PW" \
  | python3 -c 'import sys,json; d=json.load(sys.stdin); print(d.get("access_token") or sys.exit("erreur : "+json.dumps(d)))'
