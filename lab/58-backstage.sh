#!/usr/bin/env bash
# Section 58 (Q288-Q290) : Backstage, catalogue du Portfolio et test du Software Template.
# Necessite Node 24 (exige par Backstage 1.58), sans etre root (base PostgreSQL embarquee).
source "$(dirname "$0")/commun.sh"
journal q288-q290-backstage.txt
CREATE_APP_VERSION=0.9.5
APP="${BACKSTAGE_DIR:-${RUNNER_TEMP:-/tmp}/idp}"
API=http://localhost:7007/api

titre "Q288 : installation de Backstage (Node $(node -v))"
if [ ! -d "$APP" ]; then
  echo idp | npx -y "@backstage/create-app@$CREATE_APP_VERSION" --path "$APP" --skip-install >/dev/null 2>&1
fi
rm -rf "$APP/portfolio"; cp -r backstage "$APP/portfolio"
cp backstage/app-config.lab.yaml "$APP/app-config.local.yaml"
journal_app=$(mktemp)
(cd "$APP" && YARN_ENABLE_IMMUTABLE_INSTALLS=false yarn install > "$journal_app.install" 2>&1) || { tail -30 "$journal_app.install"; exit 1; }
echo "Version : $(jq -r .version "$APP/backstage.json")"
(cd "$APP" && exec setsid yarn start > "$journal_app" 2>&1) &
PID=$!
# -- tue tout le groupe de processus demarre par ce script, et seulement lui
arreter() { local c=$?; pkill -s "$(ps -o sid= -p "$(pgrep -P $PID | head -1)" 2>/dev/null | tr -d ' ')" 2>/dev/null || true; kill $PID 2>/dev/null || true
  [ $c -eq 0 ] || grep -v incomingRequest "$journal_app" | tail -40; return $c; }
trap arreter EXIT

jeton() { JETON=$(curl -sf -X POST "$API/auth/guest/refresh" | jq -er .backstageIdentity.token); }
attends 240 jeton; jeton
appel() { curl -sf -H "Authorization: Bearer $JETON" -H 'Content-Type: application/json' "$@"; }
echo "Backstage repond et la connexion invite fonctionne."

titre "Q289 : catalogue"
present() { appel "$API/catalog/entities/by-name/$1" >/dev/null; }
for e in component/default/portfolio-frontend component/default/portfolio-api-service template/default/nouveau-service; do attends 120 present "$e"; done
appel "$API/catalog/entities?filter=spec.owner=group:default/plateforme" \
  | jq -r '.[] | "\(.kind)\t\(.metadata.name)\t\(.spec.type // "-")"' | sort

titre "Q290 : essai a blanc du Software Template (aucun depot reel cree)"
SORTIE="$(mktemp -d)/service-demo"; mkdir -p "$SORTIE"
APP_YAML="$APP/node_modules/yaml" python3 - "$SORTIE/../requete.json" <<'PY'
import base64, json, pathlib, sys, subprocess
racine = pathlib.Path("backstage/template")
fichiers = [{"path": str(f.relative_to(racine)), "base64Content": base64.b64encode(f.read_bytes()).decode()}
            for f in racine.rglob("*") if f.is_file() and f.name != "template.yaml"]
modele = json.loads(subprocess.check_output(
    ["node", "-e", "const y=require(process.argv[1]);console.log(JSON.stringify(y.parse(require('fs').readFileSync('backstage/template/template.yaml','utf8'))))",
     __import__("os").environ["APP_YAML"]]))
json.dump({"template": modele, "secrets": {}, "directoryContents": fichiers,
           "values": {"name": "service-demo", "description": "Service de demonstration", "owner": "group:default/plateforme",
                      "replicas": 2, "repoUrl": "github.com?owner=soulaymahableni&repo=service-demo"}}, open(sys.argv[1], "w"))
PY
appel -X POST "$API/scaffolder/v2/dry-run" --data @"$SORTIE/../requete.json" > "$SORTIE/../reponse.json"
jq -r '.log[].body.message' "$SORTIE/../reponse.json" | grep -E '^(Beginning|Finished|Skipping)'
python3 - "$SORTIE" <<'PY'
import base64, json, pathlib, sys
dest = pathlib.Path(sys.argv[1]).resolve()
for f in json.load(open(dest.parent / "reponse.json"))["directoryContents"]:
    p = (dest / f["path"]).resolve()
    assert p.is_relative_to(dest)
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_bytes(base64.b64decode(f["base64Content"]))
PY
echo "Fichiers generes :"; (cd "$SORTIE" && find . -type f | sort)
if grep -rn 'values\.' "$SORTIE"; then echo "ECHEC : variable non remplacee"; exit 1; fi
echo "Tests du service genere :"; (cd "$SORTIE" && node --test 2>&1 | grep -E '^(# |ℹ )(tests|pass|fail)')
if docker info >/dev/null 2>&1 && [ -z "${SANS_DOCKER:-}" ]; then
  docker build -q -t service-demo "$SORTIE" >/dev/null
  docker run -d --rm --name service-demo -p 18080:8080 service-demo >/dev/null
  attends 30 curl -sf http://localhost:18080/health
  echo "Conteneur du service genere : $(curl -s http://localhost:18080/health)"; docker stop service-demo >/dev/null
  kubectl kustomize "$SORTIE/k8s" | grep -E '^kind:' | sort | uniq -c
fi
titre "SUCCES section 58"
