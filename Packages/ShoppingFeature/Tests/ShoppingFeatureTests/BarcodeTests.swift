import Testing

@testable import ShoppingFeature

struct BarcodeTests {
  @Test(arguments: [
    ("4009071035504", "4009071035504"),
    ("4 009071 035504", "4009071035504"),
    ("036000291452", "0036000291452"),
    ("04009071035504", "4009071035504"),
    ("96385074", "96385074"),
    ("0000096385074", "96385074"),
    ("00000096385074", "96385074"),
    ("14006381333938", "14006381333938"),
  ])
  func valid(text: String, digits: String) {
    #expect(Barcode(text)?.digits == digits)
  }

  @Test(arguments: ["", "4009071035505", "40090710355", "2280261", "0000000000000", "40090710355O4", "٤٠٠٩٠٧١٠٣٥٥٠٤"])
  func invalid(text: String) {
    #expect(Barcode(text) == nil)
  }
}
