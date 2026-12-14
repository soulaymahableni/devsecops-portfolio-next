// Q248 : le flag change la reponse sans redemarrer l'application
const fs = require("fs");
const os = require("os");
const path = require("path");

const dir = fs.mkdtempSync(path.join(os.tmpdir(), "flags-"));
const file = path.join(dir, "flags.json");
process.env.FEATURE_FLAGS_FILE = file;

jest.mock("../src/db", () => ({ message: { create: jest.fn() } }));

const request = require("supertest");
const app = require("../src/app");

const ecrire = (valeur) => fs.writeFileSync(file, JSON.stringify({ "disponibilite-freelance": valeur }));
const attendre = (ms) => new Promise((r) => setTimeout(r, ms));

describe("Feature flag OpenFeature", () => {
  test("fichier absent : la fonctionnalité reste éteinte", async () => {
    const res = await request(app).get("/api/profile");
    expect(res.status).toBe(200);
    expect(res.body.disponibilite).toBeUndefined();
  });

  test("flag à true : le champ apparaît sans redémarrer", async () => {
    ecrire(true);
    await attendre(1100); // TTL de relecture
    const res = await request(app).get("/api/profile");
    expect(res.body.disponibilite).toMatch(/freelance/);
    const flags = await request(app).get("/api/features");
    expect(flags.body).toEqual({ "disponibilite-freelance": true });
  });

  test("flag repassé à false : le champ disparaît", async () => {
    ecrire(false);
    await attendre(1100);
    const res = await request(app).get("/api/profile");
    expect(res.body.disponibilite).toBeUndefined();
  });

  test("fichier invalide : valeur par défaut, pas d'erreur", async () => {
    fs.writeFileSync(file, "pas du json");
    await attendre(1100);
    const res = await request(app).get("/api/profile");
    expect(res.status).toBe(200);
    expect(res.body.disponibilite).toBeUndefined();
  });
});
