const express = require("express");
const cors = require("cors");
const helmet = require("helmet");
const rateLimit = require("express-rate-limit");
const { z } = require("zod");
const prisma = require("./db");
const { observability, metricsHandler, withSpan } = require("./observability");
const { publishContact, isEnabled } = require("./aws");
const { profile, projects, skills } = require("./data/portfolio");
const { flagEnabled, allFlags } = require("./features"); // Q248 : OpenFeature
const { createAuth } = require("./auth"); // Q259-Q261 : Keycloak

const app = express(); // nosemgrep: javascript.express.security.audit.express-check-csurf-middleware-usage.express-check-csurf-middleware-usage -- API JSON stateless, sans cookie ni session : CSRF non applicable

app.disable("x-powered-by");
app.set("trust proxy", 1); // l'API est derrière le frontend Next (proxy)
app.use(observability); // Q220-Q223
app.use(helmet()); // Q50
app.use(cors({ origin: process.env.CORS_ORIGIN || "http://localhost:3000" }));
app.use(express.json({ limit: "10kb" }));
app.get("/metrics", metricsHandler); // Q220 : lu par Prometheus, hors /api donc non expose par Ingress

// Routes existantes
app.get("/api/health", (req, res) => {
  res.json({
    status: "ok",
    message: "API opérationnelle",
    uptime: process.uptime(),
    timestamp: new Date().toISOString(),
  });
});
// Q248 : la route existe toujours ; le champ "disponibilite" n'apparait que si le flag est allume
app.get("/api/profile", async (req, res, next) => {
  try {
    const actif = await flagEnabled("disponibilite-freelance");
    res.json(actif ? { ...profile, disponibilite: "Disponible pour missions freelance et stage PFE" } : profile);
  } catch (err) {
    next(err);
  }
});
// Q248 : etat des flags (aucune donnee sensible), utile pour verifier une activation
app.get("/api/features", async (req, res, next) => {
  try {
    res.json(await allFlags());
  } catch (err) {
    next(err);
  }
});
app.get("/api/projects", (req, res) => res.json(projects));
app.get("/api/projects/:slug", (req, res) => {
  const project = projects.find((p) => p.slug === req.params.slug);
  if (!project) return res.status(404).json({ error: "Projet introuvable" });
  res.json(project);
});
app.get("/api/skills", (req, res) => res.json(skills));

// Q51 : rate limiting sur la route sensible
const contactLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: Number(process.env.CONTACT_RATE_LIMIT || 5),
  standardHeaders: true,
  legacyHeaders: false,
  message: { error: "Trop de requêtes, réessayez plus tard" },
});

// Q48 : validation stricte avec Zod
const contactSchema = z
  .object({
    name: z.string().trim().min(2).max(100),
    email: z.string().trim().email().max(150),
    message: z.string().trim().min(5).max(2000),
  })
  .strict(); // refuse les champs inconnus

// Q46 : POST /api/contact
app.post("/api/contact", contactLimiter, async (req, res, next) => {
  const result = contactSchema.safeParse(req.body);
  if (!result.success) {
    return res.status(400).json({
      error: "Données invalides",
      details: result.error.issues.map((i) => ({
        field: i.path.join("."),
        message: i.message,
      })),
    });
  }
  // Q54 : l'enregistrement en base viendra ici
  try {
    const saved = await withSpan(
      req,
      "postgresql INSERT Message",
      { "db.system.name": "postgresql", "db.operation.name": "INSERT", "db.collection.name": "Message", "peer.service": "postgres" },
      () => prisma.message.create({ data: result.data })
    );
    // Q114 : archive S3 + notification SQS (Floci). Un échec ne bloque pas la réponse.
    let notification = "désactivée";
    try {
      const publier = () => publishContact({ id: saved.id, ...result.data });
      // le span Floci n'existe que si Floci est reellement appele
      const sent = isEnabled()
        ? await withSpan(req, "floci S3 PutObject + SQS SendMessage", { "peer.service": "floci", "rpc.system": "aws-api" }, publier)
        : await publier();
      if (sent.enabled) notification = "envoyée";
    } catch (awsErr) {
      notification = "échec";
      console.warn("Service AWS indisponible :", awsErr.name);
    }
    res.status(201).json({ message: "Message reçu", id: saved.id, notification });
  } catch (err) {
    next(err);
  }
});

// Q259-Q261 : routes protegees par jeton Keycloak, puis par role
const { authenticate, requireRole } = createAuth();
const authLimiter = rateLimit({ windowMs: 60 * 1000, limit: 60, standardHeaders: true, legacyHeaders: false });
app.get("/api/me", authLimiter, authenticate, (req, res) => res.json(req.auth));
app.get("/api/developer/info", authLimiter, authenticate, requireRole("developer", "admin"), (req, res) =>
  res.json({ message: "Zone reservee aux developpeurs", utilisateur: req.auth.username }),
);
app.get("/api/admin/secret", authLimiter, authenticate, requireRole("admin"), (req, res) =>
  res.json({ message: "Zone reservee aux administrateurs", utilisateur: req.auth.username }),
);

app.use((req, res) => res.status(404).json({ error: "Route introuvable" }));

// Q49 : gestion centralisée des erreurs (en dernier)
app.use((err, req, res, next) => {
  if (err.type === "entity.parse.failed") {
    return res.status(400).json({ error: "JSON mal formé" });
  }
  if (err.type === "entity.too.large") {
    return res.status(413).json({ error: "Requête trop volumineuse" });
  }
  console.error(err);
  res.status(err.status || 500).json({ error: "Erreur interne du serveur" });
});

module.exports = app;
