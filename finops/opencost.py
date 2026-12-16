#!/usr/bin/env python3
# Q298 : couts par namespace estimes par OpenCost (API locale via port-forward sur 9003).
import sys, json, http.client
fenetre = sys.argv[1] if len(sys.argv) > 1 else "2d"
conn = http.client.HTTPConnection("127.0.0.1", 9003, timeout=30)
conn.request("GET", "/allocation/compute?window=" + fenetre + "&aggregate=namespace&accumulate=true")
d = json.loads(conn.getresponse().read())
data = d.get("data") or []
if not data:
    sys.exit("pas de donnees : " + json.dumps(d)[:300])
rows = sorted(data[0].values(), key=lambda a: a.get("totalCost", 0), reverse=True)
print("%-28s %8s %8s %9s %11s" % ("namespace", "CPU $", "RAM $", "total $", "effic. CPU"))
for a in rows[:12]:
    print("%-28s %8.3f %8.3f %9.3f %10.0f%%" % (a["name"], a.get("cpuCost", 0), a.get("ramCost", 0), a.get("totalCost", 0), 100 * a.get("cpuEfficiency", 0)))
print("TOTAL (%s) : %.3f USD" % (fenetre, sum(a.get("totalCost", 0) for a in rows)))
