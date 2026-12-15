// Q259-Q261 : validation des jetons Keycloak (OpenID Connect) et controle des roles.
// L'API ne stocke aucun secret : elle verifie la SIGNATURE du jeton avec la cle publique de Keycloak
// (JWKS), puis l'emetteur (iss), l'audience (aud) et l'expiration (exp).
const { createRemoteJWKSet, jwtVerify, errors } = require("jose");

function lireConfig(env = process.env) {
  const issuer = env.KEYCLOAK_ISSUER;
  const jwksUri = env.KEYCLOAK_JWKS_URI || (issuer ? `${issuer}/protocol/openid-connect/certs` : undefined);
  return { issuer, jwksUri, audience: env.KEYCLOAK_AUDIENCE || "portfolio-api" };
}

// key : cle publique fournie directement (tests). Sinon : jeu de cles distant de Keycloak (mis en cache).
function createAuth({ key, issuer, audience, jwksUri } = {}) {
  const cfg = { ...lireConfig(), ...(issuer ? { issuer } : {}), ...(audience ? { audience } : {}), ...(jwksUri ? { jwksUri } : {}) };
  let distant;
  const resoudre = () => {
    if (key) return key;
    if (!distant) distant = createRemoteJWKSet(new URL(cfg.jwksUri), { timeoutDuration: 3000, cooldownDuration: 10000 });
    return distant;
  };

  async function authenticate(req, res, next) {
    const [type, jeton] = (req.headers.authorization || "").split(" ");
    if (type !== "Bearer" || !jeton) {
      return res.status(401).json({ error: "Jeton manquant" });
    }
    if (!cfg.issuer || (!key && !cfg.jwksUri)) {
      return res.status(503).json({ error: "Authentification non configuree" });
    }
    try {
      const { payload } = await jwtVerify(jeton, resoudre(), { issuer: cfg.issuer, audience: cfg.audience });
      req.auth = {
        sub: payload.sub,
        username: payload.preferred_username,
        roles: (payload.realm_access && payload.realm_access.roles) || [],
      };
      return next();
    } catch (err) {
      const expire = err instanceof errors.JWTExpired;
      return res.status(401).json({ error: expire ? "Jeton expire" : "Jeton invalide" });
    }
  }

  // 401 = on ne sait pas qui vous etes ; 403 = on sait, mais ce role n'est pas autorise
  const requireRole = (...autorises) => (req, res, next) => {
    const roles = (req.auth && req.auth.roles) || [];
    if (autorises.some((r) => roles.includes(r))) return next();
    return res.status(403).json({ error: "Acces refuse : role insuffisant" });
  };

  return { authenticate, requireRole };
}

module.exports = { createAuth, lireConfig };
