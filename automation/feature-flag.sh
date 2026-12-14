#!/usr/bin/env bash
# Q248 : allume ou eteint un feature flag dans un environnement, SANS nouvelle image
# ni redemarrage : seul le ConfigMap feature-flags change (branche gitops, suivie par Argo CD).
# usage : feature-flag.sh <dev|staging|prod> <on|off>      (DRY_RUN=0 pour pousser)
set -euo pipefail
ENVN=${1:?env} ETAT=${2:?on|off}
case "$ETAT" in on) VAL=true;; off) VAL=false;; *) echo "on ou off"; exit 1;; esac
cd "${GITOPS_DIR:-$HOME/portfolio-gitops}"
F=overlays/$ENVN/kustomization.yaml
python3 - "$F" "$VAL" <<'PY'
import re, sys
path, val = sys.argv[1:3]
t = open(path).read().rstrip("\n") + "\n"
i = t.index("\npatches:\n") + len("\npatches:\n")
head, patches = t[:i], t[i:]
assert not re.search(r"^\S", patches, re.M), "patches doit etre la derniere cle du fichier"
blocs = re.split(r"(?m)^(?=  - target:)", patches)
blocs = [b for b in blocs if b.strip() and "name: feature-flags" not in b]
blocs.append("""  - target:
      kind: ConfigMap
      name: feature-flags
    patch: |-
      - op: replace
        path: /data/flags.json
        value: '{"disponibilite-freelance": %s}'
""" % val)
open(path, "w").write(head + "".join(b if b.endswith("\n") else b + "\n" for b in blocs))
PY
git --no-pager diff -- "$F" | grep -E '^[+-] ' || echo "(aucun changement)"
if [ "${DRY_RUN:-1}" = "1" ]; then git checkout -- "$F"; echo "[dry-run] rien n'a ete commite"; exit 0; fi
git diff --quiet -- "$F" && exit 0
git commit -qam "feat(flags): disponibilite-freelance=$VAL en $ENVN" -m "Activation fonctionnelle par ConfigMap, sans nouvelle image ni redemarrage"
ok=0
for i in 1 2 3 4 5 6; do if git push -q origin gitops; then ok=1; break; fi; sleep 10; done
[ "$ok" = 1 ] || { echo "ECHEC du push vers gitops : le commit reste local"; exit 1; }
echo "pousse sur gitops : Argo CD met a jour le ConfigMap de $ENVN (la valeur arrive dans le pod en ~1 minute)"
