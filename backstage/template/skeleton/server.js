const http = require("node:http");

let requetes = 0;

const serveur = http.createServer((req, res) => {
  if (req.url === "/health") {
    res.writeHead(200, { "Content-Type": "application/json" });
    return res.end(JSON.stringify({ status: "ok" }));
  }
  if (req.url === "/metrics") {
    res.writeHead(200, { "Content-Type": "text/plain; version=0.0.4" });
    return res.end(`# TYPE http_requests_total counter\nhttp_requests_total ${requetes}\n`);
  }
  requetes += 1;
  res.writeHead(200, { "Content-Type": "application/json" });
  return res.end(JSON.stringify({ service: "${{ values.name }}" }));
});

if (require.main === module) serveur.listen(process.env.PORT || 8080, "0.0.0.0");
module.exports = serveur;
