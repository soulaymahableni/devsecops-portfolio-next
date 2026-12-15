#!/usr/bin/env bash
# Q259-Q261 : teste les routes protegees avec les jetons d'alice, bob et carol.
# usage : keycloak/verifier.sh [URL_API]   (les mots de passe sont saisis, jamais affiches)
cd "$(dirname "$0")/.."
URL=${1:-http://127.0.0.1:3100}
code() { if [ -n "${2:-}" ]; then curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $2" "$URL$1"; else curl -s -o /dev/null -w "%{http_code}" "$URL$1"; fi; }
TA=$(keycloak/token.sh alice) || exit 1
TB=$(keycloak/token.sh bob) || exit 1
TC=$(keycloak/token.sh carol) || exit 1
FAUX="${TC%?}X"
printf "%-28s %-12s %-18s %-18s\n" "Utilisateur" "/api/me" "/api/developer/info" "/api/admin/secret"
printf "%-28s %-12s %-18s %-18s\n" "sans jeton (attendu 401)" "$(code /api/me)" "$(code /api/developer/info)" "$(code /api/admin/secret)"
printf "%-28s %-12s %-18s %-18s\n" "alice [user]" "$(code /api/me "$TA")" "$(code /api/developer/info "$TA")" "$(code /api/admin/secret "$TA")"
printf "%-28s %-12s %-18s %-18s\n" "bob [user,developer]" "$(code /api/me "$TB")" "$(code /api/developer/info "$TB")" "$(code /api/admin/secret "$TB")"
printf "%-28s %-12s %-18s %-18s\n" "carol [user,dev,admin]" "$(code /api/me "$TC")" "$(code /api/developer/info "$TC")" "$(code /api/admin/secret "$TC")"
printf "%-28s %-12s %-18s %-18s\n" "jeton falsifie (attendu 401)" "$(code /api/me "$FAUX")" "$(code /api/developer/info "$FAUX")" "$(code /api/admin/secret "$FAUX")"
