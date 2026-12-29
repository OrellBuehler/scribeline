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
const collect = (value) => {
  for (const node of list(value)) {
    if (typeof node !== "object") continue;
    if (isType(node, "ProductGroup")) {
      const { hasVariant, ...group } = node;
      for (const key of codeKeys) delete group[key];
      const { url, "@id": id, sku, mpn, offers, ...shared } = group;
      const variants = list(hasVariant).map((variant) => ({ ...shared, ...variant }));
      products.push(...(variants.length === 1 ? variants : [group, ...variants]));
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
const fit = (address) => {
  try {
    const url = new URL(address, location.href);
    const path = (one) => decodeURI(one.pathname).replace(/\/$/, "");
    const query = [...url.searchParams];
    if (path(url) !== path(location)) return -1;
    return query.every(([name, value]) => shown.getAll(name).includes(value)) ? 1 + query.length : 0;
  } catch {
    return -1;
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
  const isOtherVariant = top === 0 && (own.length > 0 || addresses.length === 1);
  return isOtherVariant ? -1 : top;
};
const headings = [...document.querySelectorAll("h1")].map((heading) => words(heading.textContent));
const isNamed = (node) => {
  const name = words(plain(text(node.name)));
  return [words(document.title), ...headings].some((one) => (name.length > 3 && one.includes(name)) || (one.length > 3 && name.includes(one)));
};
const here = highest(products, rank);
const possible = here.length > 0 ? here : products.filter((node) => rank(node) === 0 || isNamed(node));
const named = possible.filter(isNamed);
const candidates = possible.length > 1 && (named.length > 0 || here.length === 0) ? named : possible;
const product = candidates[0];
const isCertain = new Set(candidates.map((node) => String(codes(node)))).size === 1;

const meta = (...names) => {
  for (const name of names) {
    const content = document.querySelector(`meta[property="${name}"], meta[name="${name}"], meta[itemprop="${name}"]`)?.content;
    if (content) return content;
  }
};
const allOffers = isCertain ? flatOffers(product) : [];
const placed = highest(allOffers, (offer) => (isAddress(offer.url) ? fit(offer.url) : 0));
const codesOf = (some) => [...new Set(some.flatMap(codes))];
const offers = placed.length > 0 ? placed : codesOf(allOffers).length <= 1 ? allOffers : [];
const inOffers = (read) => offers.map(read).find((value) => value != null);
const offerCodes = codesOf(offers);
const image = list(product?.image)[0];
const brand = list(product?.brand)[0];

return JSON.stringify({
  address: location.href,
  title: plain(meta("og:title") ?? document.title),
  siteName: meta("og:site_name"),
  hasProduct: product != null,
  name: plain(text(product?.name)),
  brand: plain(text(brand?.name ?? brand) ?? meta("product:brand")),
  description: plain(text(product?.description) ?? meta("og:description", "description")),
  articleNumber: inOffers((offer) => text(offer.sku)) ?? text(product?.sku) ?? text(product?.mpn) ?? meta("product:retailer_item_id"),
  codes: isCertain
    ? [...(offerCodes.length === 1 ? offerCodes : codes(product)), meta("product:ean", "product:gtin")].filter(Boolean)
    : [],
  price:
    inOffers((offer) => text(offer.price) ?? text(list(offer.priceSpecification)[0]?.price) ?? text(offer.lowPrice)) ??
    meta("product:price:amount", "og:price:amount"),
  currency:
    inOffers((offer) => text(offer.priceCurrency) ?? text(list(offer.priceSpecification)[0]?.priceCurrency)) ??
    meta("product:price:currency", "og:price:currency"),
  image: text(image?.url ?? image?.contentUrl ?? image) ?? meta("og:image:secure_url", "og:image"),
  text: includingText ? (document.querySelector("main") ?? document.body).innerText.slice(0, 40000) : undefined,
});
