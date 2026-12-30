const list = (value) => [value].flat().filter((item) => item != null);
const text = (value) => {
  const first = list(value)[0];
  return first == null || typeof first === "object" ? undefined : String(first);
};
const plain = (value) => {
  if (value == null) return undefined;
  const html = value.replace(/<br[^>]*>|<\/(p|li|div|h\d)>/gi, "\n");
  return new DOMParser().parseFromString(html, "text/html").body.textContent;
};
const words = (value) => (value ?? "").toLowerCase().split(/\s+/).filter(Boolean).join(" ");
const codeKeys = ["gtin13", "gtin", "gtin14", "gtin8", "gtin12", "ean"];
const codes = (node) => codeKeys.flatMap((key) => list(node?.[key])).map(String);

const meta = (...names) => {
  for (const name of names) {
    const content = document.querySelector(`meta[property="${name}"], meta[name="${name}"], meta[itemprop="${name}"]`)?.content;
    if (content) return content;
  }
};

const readMicrodata = (scope) => {
  const node = { "@type": scope.getAttribute("itemtype")?.split("/").pop() };
  for (const element of scope.querySelectorAll("[itemprop]")) {
    if (element.parentElement.closest("[itemscope]") !== scope) continue;
    for (const name of element.getAttribute("itemprop").split(/\s+/)) {
      const isAddress = element.matches("link, img") || ["url", "image"].includes(name);
      node[name] ??= element.hasAttribute("itemscope")
        ? readMicrodata(element)
        : element.getAttribute("content") ??
          (isAddress ? element.getAttribute("href") ?? element.getAttribute("src") : null) ??
          element.textContent.trim();
    }
  }
  return node;
};

const isType = (node, type) => list(node["@type"]).some((name) => String(name).split("/").pop() === type);
const products = [];
const groupVariants = new Set();
const collect = (value) => {
  for (const node of list(value)) {
    if (typeof node !== "object") continue;
    if (isType(node, "ProductGroup")) {
      const { hasVariant, ...group } = node;
      for (const key of codeKeys) delete group[key];
      const { url, "@id": id, sku, mpn, offers, ...shared } = group;
      const variants = list(hasVariant).map((variant) => ({ ...shared, ...variant }));
      products.push(...(variants.length === 1 ? variants : [group, ...variants]));
      variants.forEach((variant) => groupVariants.add(variant));
    } else if (isType(node, "Product")) {
      products.push(node);
    }
    collect(node["@graph"]);
    collect(node.mainEntity);
  }
};
for (const script of document.querySelectorAll('script[type="application/ld+json"]')) {
  try {
    collect(JSON.parse(script.textContent));
  } catch {}
}
for (const scope of document.querySelectorAll('[itemscope][itemtype*="schema.org/Product"]')) {
  if (!scope.parentElement?.closest("[itemscope]")?.matches('[itemtype*="schema.org/Product"]')) collect(readMicrodata(scope));
}

const shown = new URLSearchParams(location.search);
const query = (url) => [...url.searchParams].filter(([name]) => !/^(utm_.*|ref|gclid|fbclid)$/.test(name));
const fit = (address) => {
  try {
    const url = new URL(address, location.href);
    const path = (one) => decodeURI(one.pathname).replace(/\/$/, "");
    if (path(url) !== path(location)) return -1;
    return query(url).every(([name, value]) => shown.getAll(name).includes(value)) ? 1 + query(url).length : 0;
  } catch {
    return -1;
  }
};
const isOtherVariant = (address) => {
  try {
    const url = new URL(address, location.href);
    return query(url).some(([name, value]) => shown.has(name) && !shown.getAll(name).includes(value));
  } catch {
    return false;
  }
};
const flatOffers = (node) => list(node?.offers).flatMap((offer) => [offer, ...list(offer.offers)]);
const isAddress = (value) => typeof value === "string" && /^(https?:|\/)/i.test(value);
const highest = (nodes, rank) => {
  const top = Math.max(1, ...nodes.map(rank));
  return nodes.filter((node) => rank(node) === top);
};
const rank = (node) => {
  const own = [node.url, node["@id"]].filter(isAddress);
  const addresses = own.length > 0 ? own : flatOffers(node).map((offer) => offer.url).filter(isAddress);
  if (addresses.length === 0) return 0;
  const top = Math.max(...addresses.map(fit));
  return top === 0 && (own.length > 0 || addresses.length === 1) ? -1 : top;
};
const titles = [meta("og:title"), document.title].filter(Boolean).flatMap((title) => [title, title.split(/\||\s[-–—]\s/)[0]]);
const headings = [...[...document.querySelectorAll("h1")].map((heading) => heading.textContent), ...titles].map(words).filter(Boolean);
const nameOf = (node) => words(plain(text(node.name)));
const brandOf = (node) => text(list(node.brand)[0]?.name ?? node.brand);
const nameRank = (node) => {
  const name = nameOf(node);
  if (name && [name, `${words(plain(brandOf(node)))} ${name}`].some((one) => headings.includes(one))) return 2;
  return name.length > 3 && headings.some((one) => one.includes(name)) ? 1 : 0;
};
const here = highest(products, rank);
const possible = here.length > 0 ? here : products.filter((node) => rank(node) === 0 || nameRank(node) === 2);
const named = highest(possible, nameRank);
const likely = named.length > 0 ? named : here.length > 0 || possible.length === 1 ? possible : [];
const candidates = new Set(likely.map(nameOf)).size === 1 ? likely : [];
const isCertain = here.length > 0 || candidates.some((node) => nameRank(node) === 2);
const pick = (read) => candidates.map(read).find((value) => value != null);

const placedOffers = (node) => highest(flatOffers(node), (offer) => (isAddress(offer.url) ? fit(offer.url) : 0));
const shownOffers = candidates.flatMap((node) => {
  const placed = placedOffers(node);
  if (placed.length > 0) return placed;
  const all = flatOffers(node).filter((offer) => !isOtherVariant(offer.url));
  return new Set(all.flatMap(codes).map((code) => code.replace(/^0+/, ""))).size > 1 ? [] : all;
});
const agreed = (lists) => (lists.every((one) => one.length > 0) ? lists.flat() : []);
const codesOf = (node) => {
  const offers = flatOffers(node).filter((offer) => !offer.offers);
  if (!offers.some((offer) => codes(offer).length > 0)) return [node, ...flatOffers(node)].flatMap(codes);
  const placed = placedOffers(node).filter((offer) => !offer.offers);
  if (placed.length > 0) return agreed(placed.map(codes));
  const found = agreed(offers.filter((offer) => !isOtherVariant(offer.url)).map(codes));
  return found.length > 0 ? [...found, ...codes(node)] : [];
};
const isVariant = (node) => groupVariants.has(node);
const shownCodes = [
  ...candidates.filter((node) => !isVariant(node)).flatMap(codesOf),
  ...agreed(candidates.filter(isVariant).map(codesOf)),
];
const inOffers = (read) => shownOffers.map(read).find((value) => value != null);
const image = pick((node) => list(node.image)[0]);

return JSON.stringify({
  address: location.href,
  title: plain(meta("og:title") ?? document.title),
  siteName: meta("og:site_name"),
  hasProduct: candidates.length > 0,
  name: plain(pick((node) => text(node.name))),
  brand: plain(pick(brandOf) ?? meta("product:brand")),
  description: plain(pick((node) => text(node.description)) ?? meta("og:description", "description")),
  articleNumber: inOffers((offer) => text(offer.sku)) ?? pick((node) => text(node.sku) ?? text(node.mpn)) ?? meta("product:retailer_item_id"),
  codes: [...new Set([...(isCertain ? shownCodes : []), meta("product:ean", "product:gtin")])].filter(Boolean),
  price:
    inOffers((offer) => text(offer.price) ?? text(list(offer.priceSpecification)[0]?.price) ?? text(offer.lowPrice)) ??
    meta("product:price:amount", "og:price:amount"),
  currency:
    inOffers((offer) => text(offer.priceCurrency) ?? text(list(offer.priceSpecification)[0]?.priceCurrency)) ??
    meta("product:price:currency", "og:price:currency"),
  image: text(image?.url ?? image?.contentUrl ?? image) ?? meta("og:image:secure_url", "og:image"),
  text: includingText ? (document.querySelector("main") ?? document.body).innerText.slice(0, 40000) : undefined,
});
