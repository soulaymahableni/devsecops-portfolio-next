const test = require("node:test");
const assert = require("node:assert");
const serveur = require("./server");

test("/health repond ok et /metrics compte les requetes", async () => {
  await new Promise((r) => serveur.listen(0, r));
  const base = `http://127.0.0.1:${serveur.address().port}`;
  assert.deepStrictEqual(await (await fetch(`${base}/health`)).json(), { status: "ok" });
  await (await fetch(base)).text();
  assert.match(await (await fetch(`${base}/metrics`)).text(), /http_requests_total 1/);
  serveur.closeAllConnections();
  serveur.close();
});
