const { sign } = require("crypto");
const { readFileSync } = require("fs");
const { CKEnvironment, PromisesApi } = require("@apple/cktool.database");
const { File, createConfiguration } = require("@apple/cktool.target.nodejs");

const names = [
  "BUNDLE_ID",
  "APPLE_TEAM_ID",
  "APP_STORE_CONNECT_KEY",
  "APP_STORE_CONNECT_KEY_ID",
  "APP_STORE_CONNECT_ISSUER_ID",
  "CLOUDKIT_MANAGEMENT_TOKEN",
];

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
  return async (path, hint) => {
    const response = await fetch(`https://api.appstoreconnect.apple.com/v1/${path}`, {
      headers: { Authorization: `Bearer ${content}.${signature}` },
    });
    const body = await response.text();
    if (!response.ok) throw new Error(`${hint} ${body.replace(/\s+/g, " ")}`);
    return JSON.parse(body);
  };
}

async function checkApp(env) {
  const get = appStoreConnect(env);
  const apps = await get(`apps?filter[bundleId]=${env.BUNDLE_ID}`, "App Store Connect refused the key.");
  if (!apps.data.some((app) => app.attributes.bundleId === env.BUNDLE_ID)) {
    throw new Error(`App Store Connect has no app with the bundle ID ${env.BUNDLE_ID}.`);
  }
  const ids = await get(
    `bundleIds?filter[identifier]=${env.BUNDLE_ID}&include=bundleIdCapabilities&limit[bundleIdCapabilities]=50`,
    "The capabilities of the App ID cannot be read."
  );
  const id = ids.data.find((id) => id.attributes.identifier === env.BUNDLE_ID);
  const linked = new Set(id?.relationships.bundleIdCapabilities.data?.map((capability) => capability.id));
  const enabled = ids.included?.filter(({ id }) => linked.has(id)).map(({ attributes }) => attributes.capabilityType);
  for (const capability of ["ICLOUD", "PUSH_NOTIFICATIONS"]) {
    if (!enabled?.includes(capability)) throw new Error(`The App ID ${env.BUNDLE_ID} lacks ${capability}.`);
  }
  console.log("App Store Connect knows the app and accepts the key.");
}

async function importSchema(env, path) {
  const api = new PromisesApi({
    configuration: createConfiguration(),
    security: { ManagementTokenAuth: env.CLOUDKIT_MANAGEMENT_TOKEN },
  });
  try {
    await api.importSchema({
      teamId: env.APPLE_TEAM_ID,
      containerId: `iCloud.${env.BUNDLE_ID}`,
      environment: CKEnvironment.DEVELOPMENT,
      file: new File([readFileSync(path)], "schema.ckdb"),
    });
  } catch (error) {
    throw new Error(`CloudKit refused the schema: ${JSON.stringify(error.result ?? error.message)}`);
  }
  console.log("Imported the schema into CloudKit's development environment.");
}

async function main() {
  const env = Object.fromEntries(names.map((name) => [name, process.env[name]?.trim()]));
  const missing = names.filter((name) => !env[name]);
  if (missing.length) throw new Error(`Missing: ${missing.join(", ")}`);
  await checkApp(env);
  await importSchema(env, process.argv[2]);
}

main().catch((error) => {
  console.error(`::error::${error.message}`);
  process.exit(1);
});
