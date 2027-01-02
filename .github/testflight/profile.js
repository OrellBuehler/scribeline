const { X509Certificate } = require("crypto");
const { readFileSync, writeFileSync } = require("fs");
const { join } = require("path");
const { readEnv, appStoreConnect } = require("./app-store-connect");

async function findCertificate(api, path) {
  const content = new X509Certificate(readFileSync(path)).raw.toString("base64");
  const { data } = await api("certificates?limit=200", "The certificates cannot be read.");
  const certificate = data.find(({ attributes }) => attributes.certificateContent === content);
  if (!certificate) throw new Error("Apple does not list the distribution certificate. It was revoked or belongs to another team.");
  return certificate;
}

async function findProfile(api, name, certificate) {
  const { data } = await api(
    `profiles?filter[name]=${encodeURIComponent(name)}&include=certificates&limit[certificates]=50`,
    "The profiles cannot be read."
  );
  for (const profile of data.filter(({ attributes }) => attributes.name === name)) {
    const signers = profile.relationships.certificates.data ?? [];
    if (profile.attributes.profileState === "ACTIVE" && signers.some(({ id }) => id === certificate.id)) return profile;
    await api(`profiles/${profile.id}`, "The outdated profile cannot be deleted.", { method: "DELETE" });
  }
}

async function createProfile(api, name, certificate, identifier) {
  const ids = await api(`bundleIds?filter[identifier]=${identifier}`, "The App ID cannot be read.");
  const id = ids.data.find(({ attributes }) => attributes.identifier === identifier);
  if (!id) throw new Error(`There is no App ID ${identifier}.`);
  const { data } = await api("profiles", "The profile cannot be created.", {
    method: "POST",
    data: {
      type: "profiles",
      attributes: { name, profileType: "IOS_APP_STORE" },
      relationships: {
        bundleId: { data: { type: "bundleIds", id: id.id } },
        certificates: { data: [{ type: "certificates", id: certificate.id }] },
      },
    },
  });
  return data;
}

async function main() {
  const [certificatePath, folder] = process.argv.slice(2);
  const env = readEnv([
    "BUNDLE_ID",
    "PROFILE_NAME",
    "APP_STORE_CONNECT_KEY",
    "APP_STORE_CONNECT_KEY_ID",
    "APP_STORE_CONNECT_ISSUER_ID",
  ]);
  const api = appStoreConnect(env);
  const certificate = await findCertificate(api, certificatePath);
  const { attributes } =
    (await findProfile(api, env.PROFILE_NAME, certificate)) ??
    (await createProfile(api, env.PROFILE_NAME, certificate, env.BUNDLE_ID));
  writeFileSync(join(folder, `${attributes.uuid}.mobileprovision`), Buffer.from(attributes.profileContent, "base64"));
  console.log(`${env.PROFILE_NAME}, valid until ${attributes.expirationDate}`);
}

main().catch((error) => {
  console.error(`::error::${error.message}`);
  process.exit(1);
});
