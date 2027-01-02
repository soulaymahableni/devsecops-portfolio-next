#!/usr/bin/env bash
# Section 61 (Q302-Q306) : les trois pannes, vues par Prometheus, Alerting, Loki, Tempo et Grafana.
# La supervision est celle du projet (k8s/monitoring) ; Loki, Tempo et Grafana tournent en conteneurs Docker, comme sur la VM.
source "$(dirname "$0")/commun.sh"
journal q306-supervision.txt
C=k3d-chaos; NS=portfolio-dev
PROM=http://localhost:30090; LOKI=http://localhost:3100; TEMPO=http://localhost:3200; GRAFANA=http://localhost:3030
LOGS=$(mktemp -d); MON="$RACINE/k8s/monitoring"; ECHEC=0; FOND=()
fin() { local c=$?; [ ${#FOND[@]} -eq 0 ] || kill "${FOND[@]}" 2>/dev/null || true
  [ $c -eq 0 ] || for n in loki tempo promtail grafana; do echo "-- $n"; docker logs --tail 15 $n 2>&1 || true; done
  (exit $c) || diagnostic; exit $c; }
trap fin EXIT
heure() { date -u +%H:%M:%S; }
prom() { curl -sf -G "$PROM/api/v1/query" --data-urlencode "query=$1"; }
sonne() { prom "ALERTS{alertname=\"$1\",alertstate=\"firing\"}" | jq -e '.data.result | length > 0'; }
lentes() { curl -sf -G "$TEMPO/api/search" --data-urlencode 'q={ resource.service.name = "portfolio-api" && name = "postgresql INSERT Message" && duration > 400ms }' --data-urlencode limit=20; }
contact() { curl -s -o /dev/null -m 10 -w '%{http_code} %{time_total}' -X POST http://localhost:18000/api/contact -H 'Content-Type: application/json' \
  -d '{"name":"Chaos","email":"chaos@example.org","message":"Requete de test"}'; }
mesures() { for _ in 1 2 3 4 5; do contact | awk '{printf "  HTTP %s en %d ms\n",$1,$2*1000}'; done; }
capture() { # <url> <fichier> <hauteur>
  if npx -y playwright@1.66.1 screenshot --channel chrome --viewport-size "1600,$3" --wait-for-timeout 20000 "$1" "$RESULTATS/$2" >/tmp/capture.log 2>&1
  then echo "Capture : $2"; else tail -5 /tmp/capture.log; echo "ECHEC de la capture $2"; ECHEC=1; fi; }

titre "Preparation : cluster, Portfolio, supervision"
sudo modprobe sch_netem 2>/dev/null || { sudo apt-get update -qq; sudo apt-get install -y -qq "linux-modules-extra-$(uname -r)" >/dev/null; sudo modprobe sch_netem; }
installer_k3d; docker network create lab >/dev/null 2>&1 || true
k3d cluster create chaos --network lab --no-lb --timeout 180s -p "30090:30090@server:0:direct" --volume "$LOGS:/var/log/pods@server:0" >/dev/null
construire_images; k3d image import devsecops-portfolio:1.0 devsecops-api:1.0 -c chaos >/dev/null
HOTE=$(docker network inspect lab -f '{{(index .IPAM.Config 0).Gateway}}')

docker run -q -d --name loki --network host -v "$MON/loki/loki.yaml:/etc/loki/projet.yaml:ro" grafana/loki:3.5.0 -config.file=/etc/loki/projet.yaml >/dev/null
docker run -q -d --name tempo --network host -v "$MON/tempo/tempo.yaml:/etc/tempo.yaml:ro" grafana/tempo:2.8.1 -config.file=/etc/tempo.yaml >/dev/null
mkdir -p /tmp/positions
docker run -q -d --name promtail --network host --user 0 -v "$LOGS:/var/log/pods:ro" -v /tmp/positions:/positions \
  -v "$MON/promtail/promtail.yaml:/etc/promtail/projet.yaml:ro" grafana/promtail:3.5.0 -config.file=/etc/promtail/projet.yaml >/dev/null
# Acces anonyme : Grafana n'existe que pendant ce test, sur une machine jetable
docker run -q -d --name grafana --network host -e GF_SERVER_HTTP_PORT=3030 -e GF_AUTH_ANONYMOUS_ENABLED=true -e GF_AUTH_ANONYMOUS_ORG_ROLE=Admin \
  -v "$MON/grafana/datasource.yml:/etc/grafana/provisioning/datasources/datasource.yml:ro" \
  -v "$MON/grafana/dashboards.yml:/etc/grafana/provisioning/dashboards/dashboards.yml:ro" \
  -v "$MON/grafana/dashboard-api.json:/var/lib/grafana/dashboards/dashboard-api.json:ro" grafana/grafana:12.1.0 >/dev/null

secret_db $C $NS portfolio-secret
kubectl annotate namespace $NS chaos-mesh.org/inject=enabled >/dev/null
kubectl kustomize kustomize/overlays/lab | kubectl -n $NS apply -f - >/dev/null
kubectl -n $NS set env deployment/api "OTEL_EXPORTER_OTLP_ENDPOINT=http://$HOTE:4318" DEPLOY_ENV=dev CONTACT_RATE_LIMIT=100000 >/dev/null
kubectl -n $NS set env deployment/frontend "OTEL_EXPORTER_OTLP_ENDPOINT=http://$HOTE:4318" DEPLOY_ENV=dev >/dev/null
kubectl apply -f "$MON/prometheus.yaml" -f "$MON/kube-state-metrics.yaml" >/dev/null
for d in postgres api frontend; do kubectl -n $NS rollout status deployment/$d --timeout=300s; done
kubectl -n monitoring rollout status deployment/prometheus --timeout=240s
attends 120 curl -sf $LOKI/ready; attends 120 curl -sf $TEMPO/ready; attends 120 curl -sf $GRAFANA/api/health; attends 60 curl -sf $PROM/-/ready

titre "Q302 : Chaos Mesh"
helm repo add chaos-mesh https://charts.chaos-mesh.org >/dev/null
helm install chaos-mesh chaos-mesh/chaos-mesh -n chaos-mesh --create-namespace --version '~2.8.0' -f k8s/chaos-mesh/values.yaml --wait --timeout 6m >/dev/null
montre kubectl -n chaos-mesh get pods
# Chaos Mesh utilise iptables « legacy », absent des noyaux recents : dans ce cas, bascule sur la version nftables
sudo modprobe -a ip_tables iptable_filter 2>/dev/null || true
demon() { kubectl -n chaos-mesh exec daemonset/chaos-daemon -- "$@"; }
if demon iptables -w -L -n >/dev/null 2>&1; then echo "iptables legacy disponible"
else demon update-alternatives --set iptables /usr/sbin/iptables-nft; demon iptables -w -L -n >/dev/null; echo "iptables bascule sur nftables"; fi

# Trafic continu : environ une requete par seconde, du frontend jusqu'a PostgreSQL
( while :; do kubectl -n $NS port-forward svc/frontend 18000:3000 >/dev/null 2>&1 || true; sleep 1; done ) & FOND+=($!)
attends 60 curl -sf http://localhost:18000/
( while :; do contact >/dev/null 2>&1 || true; sleep 1; done ) & FOND+=($!)
sleep 90
titre "Situation normale ($(heure) UTC)"
mesures
echo "Traces avec un acces PostgreSQL de plus de 400 ms : $(lentes | jq '.traces // [] | length')"

titre "Q303 : suppression du pod de l'API"
ANCIEN=$(kubectl -n $NS get pod -l app=api -o jsonpath='{.items[0].metadata.name}')
echo "$(heure) pod avant la panne : $ANCIEN"; debut=$SECONDS
kubectl apply -f k8s/chaos-mesh/experiences/10-tuer-pod-api.yaml
remplace() { kubectl -n $NS get pods -l app=api -o json | jq -e --arg a "$ANCIEN" '[.items[] | select(.metadata.name != $a and any(.status.conditions[]?; .type=="Ready" and .status=="True"))] | length > 0'; }
attends 180 remplace
NOUVEAU=$(kubectl -n $NS get pods -l app=api -o json | jq -r --arg a "$ANCIEN" '[.items[] | select(.metadata.name != $a)][0].metadata.name')
echo "$(heure) remplacant pret : $NOUVEAU, soit $((SECONDS - debut)) s apres la panne"
kubectl delete -f k8s/chaos-mesh/experiences/10-tuer-pod-api.yaml >/dev/null
sleep 45

titre "Q304 : latence reseau de 500 ms (prolongee a 8 minutes pour laisser sonner l'alerte)"
echo "$(heure) debut"
sed 's/duration: "2m"/duration: "8m"/' k8s/chaos-mesh/experiences/20-latence-api.yaml | kubectl apply -f -
kubectl -n $NS wait --for=condition=AllInjected networkchaos/latence-api --timeout=90s
sleep 45; mesures
a_lentes() { lentes | jq -e '.traces | length > 0'; }
attends 120 a_lentes
lentes > /tmp/lentes.json
echo "Tempo : $(jq '.traces | length' /tmp/lentes.json) traces (20 au plus) avec un acces PostgreSQL de plus de 400 ms"
TRACE=$(jq -r '.traces | max_by(.durationMs) | .traceID' /tmp/lentes.json)
echo "Trace la plus lente : $TRACE ($(jq -r '.traces | max_by(.durationMs) | "\(.rootServiceName), \(.durationMs) ms"' /tmp/lentes.json))"
curl -sf "$TEMPO/api/traces/$TRACE" | jq -r '.batches[] | (.resource.attributes[] | select(.key=="service.name").value.stringValue) as $s | .scopeSpans[].spans[] | "  \($s) | \(.name) | \(((.endTimeUnixNano|tonumber)-(.startTimeUnixNano|tonumber))/1000000|floor) ms"'
VOLETS=$(jq -cn --arg t "$TRACE" '{a:{datasource:"tempo",queries:[{refId:"A",datasource:{type:"tempo",uid:"tempo"},queryType:"traceql",query:$t}],range:{from:"now-1h",to:"now"}}}' | jq -sRr 'rtrimstr("\n") | @uri')
capture "$GRAFANA/explore?schemaVersion=1&orgId=1&panes=$VOLETS" q306-tempo-trace-lente.png 1000
if attends 400 sonne ApiLatencyP95High; then echo "$(heure) alerte ApiLatencyP95High declenchee"; else ECHEC=1; fi
kubectl -n $NS delete networkchaos latence-api --timeout=120s
sleep 20; echo "$(heure) latence retiree :"; mesures

titre "Q305 : API indisponible (prolongee a 4 minutes)"
echo "$(heure) debut"; debut=$SECONDS
sed 's/duration: "2m"/duration: "4m"/' k8s/chaos-mesh/experiences/30-indisponibilite-api.yaml | kubectl apply -f -
if attends 220 sonne ApiTargetDown; then echo "$(heure) alerte ApiTargetDown declenchee, $((SECONDS - debut)) s apres la panne"; else ECHEC=1; fi
echo "Pendant la panne :"; mesures
capture "$PROM/alerts" q306-alerte-prometheus.png 1000
repond() { [[ "$(contact)" == 201* ]]; }
attends 420 repond
echo "$(heure) API retablie sans intervention, $((SECONDS - debut)) s apres le debut"
kubectl -n $NS delete podchaos indisponibilite-api --timeout=120s >/dev/null
calme() { ! sonne ApiTargetDown; }
attends 120 calme; echo "$(heure) alerte ApiTargetDown terminee"
sleep 45

titre "Q306 : ce que montre chaque outil"
echo "Prometheus et Alerting, alertes declenchees pendant l'essai :"
prom 'count_over_time(ALERTS{alertstate="firing"}[40m])' | jq -r '[.data.result[].metric.alertname] | unique[] | "  \(.)"'
echo "Loki, lignes de journal par pod de l'API (pod tue et remplacant) :"
curl -sf -G "$LOKI/loki/api/v1/query" --data-urlencode "query=sum by (pod)(count_over_time({namespace=\"$NS\",container=\"api\"}[40m]))" > /tmp/loki.json
jq -r '.data.result[] | "  \(.metric.pod) : \(.value[1])"' /tmp/loki.json
jq -e --arg a "$ANCIEN" --arg b "$NOUVEAU" '[.data.result[].metric.pod] | index($a) != null and index($b) != null' /tmp/loki.json >/dev/null || { echo "ECHEC : journaux incomplets"; ECHEC=1; }
echo "Tempo : trace $TRACE, retrouvee dans les journaux Loki :"
curl -sf -G "$LOKI/loki/api/v1/query_range" --data-urlencode "query={namespace=\"$NS\"} |= \"$TRACE\"" --data-urlencode since=1h | jq -r '.data.result[].values[][1]' | cut -c1-260
echo "Grafana :"
capture "$GRAFANA/d/api-portfolio?orgId=1&from=now-25m&to=now&kiosk" q306-grafana-pannes.png 2050
[ "$ECHEC" -eq 0 ] || { echo "ECHEC : une verification n'a pas abouti"; exit 1; }
titre "SUCCES section 61"
