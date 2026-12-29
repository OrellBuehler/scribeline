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

const readMicrodata = (scope) => {
  const node = { "@type": scope.getAttribute("itemtype")?.split("/").pop() };
  for (const element of scope.querySelectorAll("[itemprop]")) {
    if (element.parentElement.closest("[itemscope]") !== scope) continue;
    const value = element.hasAttribute("itemscope")
      ? readMicrodata(element)
      : element.getAttribute("content") ?? element.getAttribute("href") ?? element.getAttribute("src") ?? element.textContent.trim();
    for (const name of element.getAttribute("itemprop").split(/\s+/)) node[name] ??= value;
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
      const variants = list(hasVariant).map((variant) => ({ ...group, ...variant }));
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

const isHere = (address, includingQuery) => {
  try {
    const url = new URL(address, location.href);
    const path = (one) => one.pathname.replace(/\/$/, "");
    return path(url) === path(location) && (!includingQuery || url.search === location.search);
  } catch {
    return false;
  }
};
const addresses = (node) => [node.url, node["@id"], ...list(node.offers).map((offer) => offer.url)].filter((one) => typeof one === "string");
const onThisPath = products.filter((node) => addresses(node).some((address) => isHere(address, false)));
const product =
  products.find((node) => addresses(node).some((address) => isHere(address, true))) ??
  (onThisPath.length === 1 ? onThisPath[0] : products[0]);

const meta = (...names) => {
  for (const name of names) {
    const content = document.querySelector(`meta[property="${name}"], meta[name="${name}"], meta[itemprop="${name}"]`)?.content;
    if (content) return content;
  }
};
const offers = list(product?.offers).flatMap((offer) => [offer, ...list(offer.offers)]);
const inOffers = (read) => offers.map(read).find((value) => value != null);
const codes = (node) => ["gtin13", "gtin", "gtin14", "gtin8", "gtin12", "ean"].flatMap((key) => list(node?.[key])).map(String);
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
  articleNumber: text(product?.sku) ?? text(product?.mpn) ?? meta("product:retailer_item_id"),
  codes: [...codes(product), ...offers.flatMap(codes), meta("product:ean", "product:gtin")].filter(Boolean),
  price:
    inOffers((offer) => text(offer.price) ?? text(list(offer.priceSpecification)[0]?.price) ?? text(offer.lowPrice)) ??
    meta("product:price:amount", "og:price:amount"),
  currency:
    inOffers((offer) => text(offer.priceCurrency) ?? text(list(offer.priceSpecification)[0]?.priceCurrency)) ??
    meta("product:price:currency", "og:price:currency"),
  image: text(image?.url ?? image?.contentUrl ?? image) ?? meta("og:image:secure_url", "og:image"),
  text: includingText ? (document.querySelector("main") ?? document.body).innerText.slice(0, 40000) : undefined,
});
