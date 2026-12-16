#!/usr/bin/env python3
# Q297 et Q299 : compare CPU/RAM demandes (requests) et consommes pour chaque conteneur du cluster.
import json, subprocess, csv, sys

def k(*a):
    return subprocess.run(["kubectl", *a], capture_output=True, text=True, check=True).stdout

def cpu_m(v):
    v = str(v)
    for suf, f in (("n", 1e-6), ("u", 1e-3), ("m", 1.0)):
        if v.endswith(suf):
            return float(v[:-1]) * f
    return float(v) * 1000

def mem_mi(v):
    v = str(v)
    for suf, f in (("Ki", 1 / 1024), ("Mi", 1), ("Gi", 1024), ("Ti", 1048576), ("K", 1000 / 1048576), ("M", 1e6 / 1048576), ("G", 1e9 / 1048576)):
        if v.endswith(suf):
            return float(v[:-len(suf)]) * f
    return float(v) / 1048576

pods = json.loads(k("get", "pods", "-A", "-o", "json"))["items"]
req = {}
for p in pods:
    if p["status"].get("phase") != "Running":
        continue
    for c in p["spec"]["containers"]:
        r = c.get("resources", {}).get("requests", {})
        req[(p["metadata"]["namespace"], p["metadata"]["name"], c["name"])] = (cpu_m(r.get("cpu", 0)), mem_mi(r.get("memory", 0)))
use = {}
for ligne in k("top", "pods", "-A", "--containers", "--no-headers").splitlines():
    f = ligne.split()
    if len(f) >= 5:
        use[(f[0], f[1], f[2])] = (cpu_m(f[3]), mem_mi(f[4]))

rows = []
for key, (rc, rm) in req.items():
    uc, um = use.get(key, (0.0, 0.0))
    rows.append({"namespace": key[0], "pod": key[1], "conteneur": key[2], "cpu_demande_m": round(rc), "cpu_utilise_m": round(uc),
                 "ram_demandee_Mi": round(rm), "ram_utilisee_Mi": round(um), "ram_gaspillee_Mi": round(max(rm - um, 0))})
rows.sort(key=lambda r: r["ram_gaspillee_Mi"], reverse=True)
with open(sys.argv[1] if len(sys.argv) > 1 else "docs/resultats/q297-requests-vs-usage.csv", "w", newline="") as fh:
    w = csv.DictWriter(fh, fieldnames=list(rows[0].keys())); w.writeheader(); w.writerows(rows)

tc = sum(r["cpu_demande_m"] for r in rows); uc = sum(r["cpu_utilise_m"] for r in rows)
tm = sum(r["ram_demandee_Mi"] for r in rows); um = sum(r["ram_utilisee_Mi"] for r in rows)
sans = sum(1 for r in rows if r["cpu_demande_m"] == 0 and r["ram_demandee_Mi"] == 0)
# tarifs de reference (ordre de grandeur cloud public) : 0,031 USD par coeur-heure, 0,0042 USD par Gio-heure
cout = lambda cm, mm: round((cm / 1000 * 0.031 + mm / 1024 * 0.0042) * 730, 2)
print(f"Conteneurs analyses : {len(rows)} (dont {sans} sans aucune request)")
print(f"CPU  demande {tc} m  | utilise {uc} m  ({round(100*uc/max(tc,1))} % de la demande)")
print(f"RAM  demandee {tm} Mi | utilisee {um} Mi ({round(100*um/max(tm,1))} % de la demande)")
print(f"Cout mensuel estime sur les requests : {cout(tc, tm)} USD | sur la consommation reelle : {cout(uc, um)} USD")
print("\nTop 12 de la RAM demandee mais non utilisee :")
print(f"{'namespace/pod':60} {'RAM dem.':>9} {'RAM util.':>9} {'CPU dem.':>9} {'CPU util.':>9}")
for r in rows[:12]:
    print(f"{(r['namespace'] + '/' + r['pod'])[:60]:60} {r['ram_demandee_Mi']:>9} {r['ram_utilisee_Mi']:>9} {r['cpu_demande_m']:>9} {r['cpu_utilise_m']:>9}")
