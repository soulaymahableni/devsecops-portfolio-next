#!/usr/bin/env python3
# Q295-Q296 : metriques DORA calculees depuis l'historique Git reel (PR fusionnees dans main).
import subprocess, json, re, statistics, datetime as dt
from collections import Counter

def git(*a):
    return subprocess.run(["git", *a], capture_output=True, text=True, check=True).stdout.strip()

rows = []
for ligne in git("log", "--first-parent", "main", "--merges", "--format=%H|%P|%cI|%s").splitlines():
    _, parents, ci, sujet = ligne.split("|", 3)
    p = parents.split()
    m = re.match(r"Merge pull request #(\d+) from [^/]+/(\S+)", sujet)
    if len(p) < 2 or not m:
        continue
    commits = git("log", f"{p[0]}..{p[1]}", "--format=%aI|%s").splitlines()
    if not commits:
        continue
    premier = min(dt.datetime.fromisoformat(c.split("|")[0]) for c in commits)
    fusion = dt.datetime.fromisoformat(ci)
    sujets = [c.split("|", 1)[1].lower() for c in commits]
    branche = m.group(2)
    correctif = branche.startswith(("fix", "hotfix", "revert")) or any(s.startswith(("fix", "revert")) for s in sujets)
    rows.append({"pr": int(m.group(1)), "branche": branche, "fusion": fusion, "delai_h": round((fusion - premier).total_seconds() / 3600, 1), "correctif": correctif})

rows.sort(key=lambda r: r["fusion"])
n = len(rows)
jours = max(1, (rows[-1]["fusion"] - rows[0]["fusion"]).days + 1)
freq = round(n / jours * 7, 1)
delais = [r["delai_h"] for r in rows]
corr = [r for r in rows if r["correctif"]]
cfr = round(100 * len(corr) / n, 1)
mttr = round(statistics.median([r["delai_h"] for r in corr]), 1) if corr else None
semaines = Counter(r["fusion"].strftime("%G-W%V") for r in rows)
res = {"periode": [rows[0]["fusion"].date().isoformat(), rows[-1]["fusion"].date().isoformat()], "jours": jours, "prs_fusionnees": n,
       "deployment_frequency_par_semaine": freq, "lead_time_median_h": round(statistics.median(delais), 1), "lead_time_moyen_h": round(statistics.mean(delais), 1),
       "change_failure_rate_pct": cfr, "prs_correctives": len(corr), "mttr_approx_median_h": mttr, "par_semaine": dict(sorted(semaines.items()))}
json.dump(res, open("docs/resultats/q295-dora.json", "w"), indent=2, ensure_ascii=False)

mx = max(semaines.values()); ks = sorted(semaines); barres = []
for i, k in enumerate(ks):
    h = int(semaines[k] / mx * 120)
    barres.append(f'<rect x="{i*44+10}" y="{140-h}" width="30" height="{h}" fill="#000"/><text x="{i*44+25}" y="{134-h}" font-size="12" text-anchor="middle">{semaines[k]}</text><text x="{i*44+25}" y="158" font-size="10" text-anchor="middle">{k[-3:]}</text>')
svg = f'<svg width="{len(ks)*44+20}" height="165" xmlns="http://www.w3.org/2000/svg" font-family="Arial">{"".join(barres)}</svg>'
lignes = "".join(f'<tr><td>#{r["pr"]}</td><td>{r["branche"]}</td><td>{r["fusion"].strftime("%d/%m %H:%M")}</td><td>{r["delai_h"]} h</td><td>{"correctif" if r["correctif"] else "changement"}</td></tr>' for r in rows[-12:][::-1])
def tuile(titre, valeur, note):
    return f'<div class="t"><div class="n">{titre}</div><div class="v">{valeur}</div><div class="s">{note}</div></div>'
tuiles = (tuile("Deployment Frequency", f"{freq} / semaine", f"{n} PR fusionnees en {jours} jours")
          + tuile("Lead Time for Changes", f'{res["lead_time_median_h"]} h', f'mediane (moyenne {res["lead_time_moyen_h"]} h)')
          + tuile("Change Failure Rate", f"{cfr} %", f"{len(corr)} PR correctives sur {n}")
          + tuile("Mean Time to Recovery", f"{mttr} h" if mttr is not None else "n/a", "approximation : delai des PR correctives"))
css = "body{font-family:Arial,sans-serif;margin:30px;color:#000}h1{font-size:22px;border-bottom:3px solid #000;padding-bottom:8px}.g{display:flex;gap:14px;flex-wrap:wrap}.t{border:2px solid #000;padding:14px 18px;min-width:210px}.n{font-size:13px;text-transform:uppercase}.v{font-size:30px;font-weight:bold;margin:6px 0}.s{font-size:12px;color:#444}table{border-collapse:collapse;margin-top:8px}td,th{border:1px solid #000;padding:5px 10px;font-size:13px}th{background:#000;color:#fff}h2{font-size:16px;margin-top:26px}p{font-size:12px;max-width:760px}"
page = (f'<!DOCTYPE html><html lang="fr"><head><meta charset="utf-8"><title>DORA</title><style>{css}</style></head><body>'
        f'<h1>Metriques DORA - devsecops-portfolio-next</h1><p>Periode : {res["periode"][0]} au {res["periode"][1]}</p><div class="g">{tuiles}</div>'
        f'<h2>PR fusionnees par semaine</h2>{svg}<h2>Dernieres PR fusionnees</h2><table><tr><th>PR</th><th>Branche</th><th>Fusion</th><th>Delai</th><th>Type</th></tr>{lignes}</table>'
        f'<p>Methode : donnees tirees de l\'historique Git (fusions de PR dans main). Une PR est dite corrective si sa branche ou un de ses commits commence par fix ou revert. Le MTTR est une approximation (delai de livraison des correctifs) ; la mesure reelle d\'un incident est faite en section 62.</p></body></html>')
open("docs/dora/index.html", "w", encoding="utf-8").write(page)
print(json.dumps(res, indent=2, ensure_ascii=False))
