// Q259-Q261 : validation du jeton (signature, emetteur, audience, expiration) et controle des roles
jest.mock("../src/db", () => ({ message: { create: jest.fn() } }));
const express = require("express");
const rateLimit = require("express-rate-limit");
const request = require("supertest");
const { generateKeyPair, SignJWT } = require("jose");
const { createAuth } = require("../src/auth");

const ISSUER = "http://keycloak.test/realms/portfolio";
const AUDIENCE = "portfolio-api";
let cles, autreCle, app;

async function jeton({ roles = ["user"], cle, issuer = ISSUER, audience = AUDIENCE, expire = "5m", utilisateur = "alice" } = {}) {
  return new SignJWT({ preferred_username: utilisateur, realm_access: { roles } })
    .setProtectedHeader({ alg: "RS256" })
    .setSubject("id-" + utilisateur)
    .setIssuer(issuer)
    .setAudience(audience)
    .setIssuedAt(Math.floor(Date.now() / 1000) - (expire === "-1m" ? 600 : 0))
    .setExpirationTime(expire === "-1m" ? Math.floor(Date.now() / 1000) - 60 : expire)
    .sign(cle || cles.privateKey);
}

beforeAll(async () => {
  cles = await generateKeyPair("RS256");
  autreCle = await generateKeyPair("RS256");
  const { authenticate, requireRole } = createAuth({ key: cles.publicKey, issuer: ISSUER, audience: AUDIENCE });
  app = express();
  app.use(rateLimit({ windowMs: 60 * 1000, limit: 1000, standardHeaders: true, legacyHeaders: false }));
  app.get("/me", authenticate, (req, res) => res.json(req.auth));
  app.get("/dev", authenticate, requireRole("developer", "admin"), (req, res) => res.json({ ok: true }));
  app.get("/admin", authenticate, requireRole("admin"), (req, res) => res.json({ ok: true }));
});

const get = (url, t) => request(app).get(url).set(t ? { Authorization: `Bearer ${t}` } : {});

describe("Validation du jeton", () => {
  test("sans jeton : 401", async () => {
    expect((await get("/me")).status).toBe(401);
  });
  test("jeton valide : 200 et roles lus", async () => {
    const res = await get("/me", await jeton({ roles: ["user", "developer"] }));
    expect(res.status).toBe(200);
    expect(res.body).toMatchObject({ username: "alice", roles: ["user", "developer"] });
  });
  test("signature d'une autre cle : 401", async () => {
    expect((await get("/me", await jeton({ cle: autreCle.privateKey }))).status).toBe(401);
  });
  test("jeton expire : 401", async () => {
    const res = await get("/me", await jeton({ expire: "-1m" }));
    expect(res.status).toBe(401);
    expect(res.body.error).toMatch(/expire/);
  });
  test("mauvaise audience : 401", async () => {
    expect((await get("/me", await jeton({ audience: "autre-api" }))).status).toBe(401);
  });
  test("mauvais emetteur : 401", async () => {
    expect((await get("/me", await jeton({ issuer: "http://pirate/realms/x" }))).status).toBe(401);
  });
  test("texte quelconque a la place du jeton : 401", async () => {
    expect((await get("/me", "pas-un-jeton")).status).toBe(401);
  });
});

describe("Controle des roles (401 puis 403)", () => {
  test("role user sur la route admin : 403", async () => {
    expect((await get("/admin", await jeton({ roles: ["user"] }))).status).toBe(403);
  });
  test("role developer sur la route admin : 403", async () => {
    expect((await get("/admin", await jeton({ roles: ["user", "developer"] }))).status).toBe(403);
  });
  test("role admin sur la route admin : 200", async () => {
    expect((await get("/admin", await jeton({ roles: ["admin"] }))).status).toBe(200);
  });
  test("role developer sur la route developpeur : 200", async () => {
    expect((await get("/dev", await jeton({ roles: ["developer"] }))).status).toBe(200);
  });
  test("role user sur la route developpeur : 403", async () => {
    expect((await get("/dev", await jeton({ roles: ["user"] }))).status).toBe(403);
  });
});

describe("Routes de l'application", () => {
  test("sans configuration Keycloak et sans jeton : 401 sur /api/me", async () => {
    const appReelle = require("../src/app");
    expect((await request(appReelle).get("/api/me")).status).toBe(401);
    expect((await request(appReelle).get("/api/admin/secret")).status).toBe(401);
  });
  test("avec un jeton mais sans configuration : 503, pas de contournement", async () => {
    const appReelle = require("../src/app");
    const res = await request(appReelle).get("/api/me").set("Authorization", `Bearer ${await jeton()}`);
    expect(res.status).toBe(503);
  });
});
