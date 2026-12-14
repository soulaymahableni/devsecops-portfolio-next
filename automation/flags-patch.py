#!/usr/bin/env python3
"""Q248 : ajoute le ConfigMap feature-flags et son montage dans l'API.
usage : flags-patch.py <dossier base>   (kustomize/base ou ~/portfolio-gitops/base)
Idempotent : ne fait rien si le montage existe deja."""
import os, sys
base = sys.argv[1]
dep = os.path.join(base, "30-api-deployment.yaml")
kus = os.path.join(base, "kustomization.yaml")
cm = os.path.join(base, "06-feature-flags.yaml")

open(cm, "w").write("""# Q248 : feature flags lus par l'API via OpenFeature (fichier monte depuis ce ConfigMap).
# Changer la valeur ici change le comportement SANS redeployer l'image ni redemarrer le pod.
apiVersion: v1
kind: ConfigMap
metadata:
  name: feature-flags
data:
  flags.json: |
    {"disponibilite-freelance": false}
""")

t = open(dep).read()
if "feature-flags" not in t:
    a = "          env:\n"
    assert t.count(a) == 1, "bloc env introuvable"
    t = t.replace(a, a + "            - name: FEATURE_FLAGS_FILE\n              value: /etc/feature-flags/flags.json\n")
    a = "          # Q159 : ressources\n"
    assert t.count(a) == 1, "ancre ressources introuvable"
    t = t.replace(a, "          volumeMounts:\n            - name: feature-flags\n              mountPath: /etc/feature-flags\n              readOnly: true\n" + a)
    a = "      containers:\n"
    assert t.count(a) == 1, "ancre containers introuvable"
    t = t.replace(a, "      volumes:\n        - name: feature-flags\n          configMap:\n            name: feature-flags\n" + a)
    open(dep, "w").write(t)

k = open(kus).read()
if "06-feature-flags.yaml" not in k:
    a = "  - 05-configmap.yaml\n"
    assert k.count(a) == 1, "ancre kustomization introuvable"
    open(kus, "w").write(k.replace(a, a + "  - 06-feature-flags.yaml\n"))
print("ok :", base)
