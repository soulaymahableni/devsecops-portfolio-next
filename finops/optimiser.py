#!/usr/bin/env python3
# Q300 : reduit les requests (jamais les limits) d'apres les mesures reelles. usage : optimiser.py <dossier base>
import sys, os
base = sys.argv[1]
plan = {
    "20-frontend-deployment.yaml": [("cpu: 100m", "cpu: 10m"), ("memory: 128Mi", "memory: 64Mi")],
    "10-postgres.yaml": [("cpu: 100m", "cpu: 20m"), ("memory: 128Mi", "memory: 64Mi")],
    "30-api-deployment.yaml": [("cpu: 100m", "cpu: 20m")],
}
for fichier, remplacements in plan.items():
    chemin = os.path.join(base, fichier)
    t = open(chemin, encoding="utf-8").read()
    for ancien, nouveau in remplacements:
        assert t.count(ancien) == 1, (fichier, ancien, t.count(ancien))
        t = t.replace(ancien, nouveau)
    open(chemin, "w", encoding="utf-8").write(t)
    print("optimise :", fichier)
