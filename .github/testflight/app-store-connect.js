const { sign } = require("crypto");

function readEnv(names) {
  const env = Object.fromEntries(names.map((name) => [name, process.env[name]?.trim()]));
  const missing = names.filter((name) => !env[name]);
  if (missing.length) throw new Error(`Missing: ${missing.join(", ")}`);
  return env;
}

function appStoreConnect(env) {
  const now = Math.floor(Date.now() / 1000);
  const parts = [
    { alg: "ES256", kid: env.APP_STORE_CONNECT_KEY_ID, typ: "JWT" },
    { iss: env.APP_STORE_CONNECT_ISSUER_ID, iat: now, exp: now + 300, aud: "appstoreconnect-v1" },
  ];
  const content = parts.map((part) => Buffer.from(JSON.stringify(part)).toString("base64url")).join(".");
  const signature = sign("sha256", Buffer.from(content), {
    key: env.APP_STORE_CONNECT_KEY,
    dsaEncoding: "ieee-p1363",
  }).toString("base64url");
  return async (path, hint, { method = "GET", data } = {}) => {
    const response = await fetch(`https://api.appstoreconnect.apple.com/v1/${path}`, {
      method,
      headers: { Authorization: `Bearer ${content}.${signature}`, "Content-Type": "application/json" },
      body: data && JSON.stringify({ data }),
    });
    const body = await response.text();
    if (!response.ok) throw new Error(`${hint} ${body.replace(/\s+/g, " ")}`);
    return body ? JSON.parse(body) : undefined;
  };
}

module.exports = { readEnv, appStoreConnect };
