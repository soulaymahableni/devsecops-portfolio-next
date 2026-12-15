// Q248 : feature flags avec OpenFeature (standard ouvert, SDK serveur Node).
// Le fournisseur (provider) lit un fichier JSON monté depuis un ConfigMap Kubernetes.
// Modifier le ConfigMap change la valeur du flag SANS redéployer ni redémarrer l'API :
// le code est déjà déployé (déploiement technique), on décide ensuite de l'activer ou non
// (activation fonctionnelle).
const fs = require("fs");
const { OpenFeature, StandardResolutionReasons } = require("@openfeature/server-sdk");

const DEFAULT_FILE = "/etc/feature-flags/flags.json";
const TTL_MS = 1000; // relecture au plus une fois par seconde

class FileFlagProvider {
  constructor(file) {
    this.metadata = { name: "file-flag-provider" };
    this.runsOn = "server";
    this.file = file;
    this.cache = { at: 0, flags: {} };
  }

  read() {
    const now = Date.now();
    if (now - this.cache.at < TTL_MS) return this.cache.flags;
    let flags = {};
    try {
      flags = JSON.parse(fs.readFileSync(this.file, "utf8"));
    } catch {
      flags = {}; // fichier absent ou invalide : toutes les valeurs par défaut
    }
    this.cache = { at: now, flags };
    return flags;
  }

  resolve(flagKey, defaultValue, type) {
    const flags = this.read();
    if (Object.prototype.hasOwnProperty.call(flags, flagKey) && typeof flags[flagKey] === type) {
      return { value: flags[flagKey], reason: StandardResolutionReasons.STATIC };
    }
    return { value: defaultValue, reason: StandardResolutionReasons.DEFAULT };
  }

  async resolveBooleanEvaluation(flagKey, defaultValue) {
    return this.resolve(flagKey, defaultValue, "boolean");
  }
  async resolveStringEvaluation(flagKey, defaultValue) {
    return this.resolve(flagKey, defaultValue, "string");
  }
  async resolveNumberEvaluation(flagKey, defaultValue) {
    return this.resolve(flagKey, defaultValue, "number");
  }
  async resolveObjectEvaluation(flagKey, defaultValue) {
    return this.resolve(flagKey, defaultValue, "object");
  }
}

const provider = new FileFlagProvider(process.env.FEATURE_FLAGS_FILE || DEFAULT_FILE);
OpenFeature.setProvider(provider);
const client = OpenFeature.getClient("portfolio-api");

// Flags connus de l'API (valeur par défaut = fonctionnalité éteinte)
const FLAGS = { "disponibilite-freelance": false };

const flagEnabled = (flag) => client.getBooleanValue(flag, FLAGS[flag] ?? false);

async function allFlags() {
  const entries = await Promise.all(Object.keys(FLAGS).map(async (k) => [k, await flagEnabled(k)]));
  return Object.fromEntries(entries);
}

module.exports = { flagEnabled, allFlags, FileFlagProvider };
