# ShoppingFeature

The shopping list of a project: products with a link, an amount and a barcode, and a scanner that checks them off in the shop. `ShoppingListView(projectID:)` is the whole feature. The camera needs `NSCameraUsageDescription`.

## Amounts

- `quantity` is what the project needs, `purchasedQuantity` what was bought in parts. Once `purchasedAt` is set, everything counts as bought.
- Use `remainingQuantity` to decide whether something is still open. The floor planner changes `quantity` only while it is.
- `priceInCents` is the price of one unit as the shop shows it. The list shows no total, because shops give some prices per pack and others per m².

## Products from a shop page

The person opens the page inside the app, and `read-page.js` reads the page they see:

1. Product data for search engines (schema.org as JSON-LD or microdata), then Open Graph tags, then the page title. This often includes the EAN. If the page lists several products or variants and it is unclear which one is shown, the EAN is left out, because a wrong one is worse than none.
2. Without product data, an EAN or article number in the text, if it is clearly marked as one.
3. The on-device language model shortens the page to a few facts, where Apple Intelligence is available. A name or brand that is not on the page is dropped, and so is a fact with a number that is not on the page.

The app does not fetch pages by itself, because many shops refuse that. Everything read can be corrected before it is saved. The picture is downloaded and stored, so the list also works without reception.

`refined(with:)` can use the larger model on Private Cloud Compute by passing it to `LanguageModelSession`. That needs iOS 27 and an entitlement from Apple.

## Barcodes

`Barcode` accepts EAN-13, EAN-8, UPC-A and ITF-14 with a correct check digit and stores them in one form, so a UPC-A matches the same code read as EAN-13.

If a product has no barcode yet, scan it and pick the product. The barcode is then saved with it. A wrong barcode is replaced the same way.

A scan shows the amount, and one tap checks it off. With the switch in `ShoppingSettings`, a section for the app's settings, a scan checks off everything that is left and offers to undo it. It does this once per barcode until the scanner is closed, because the camera may read a barcode twice. If another entry has the same barcode, a button leads to it.

## Tests

`swift test` runs everything except the screens and the page reader on Linux. The simulator has no camera, so the scanner itself needs a real iPhone. Set `GALLERY_DIR` to save pictures of the screens.
