import Foundation
import StructuredQueries

@Table
public struct Part: Identifiable, Hashable, Codable, Sendable {
  public let id: UUID
  public var projectID: Project.ID
  public var name: String
  public var material: String
  public var length: Length
  public var width: Length
  public var thickness: Length
  public var quantity: Int

  public init(
    id: UUID = UUID(),
    projectID: Project.ID,
    name: String,
    material: String = "",
    length: Length,
    width: Length,
    thickness: Length,
    quantity: Int = 1
  ) {
    self.id = id
    self.projectID = projectID
    self.name = name
    self.material = material
    self.length = length
    self.width = width
    self.thickness = thickness
    self.quantity = quantity
  }
}

@Table
public struct Purchase: Identifiable, Hashable, Codable, Sendable {
  public let id: UUID
  public var projectID: Project.ID
  public var stepID: Step.ID?
  public var name: String
  public var quantity: Double
  public var unit: String
  public var priceInCents: Int?
  public var shop: String
  public var purchasedAt: Date?

  public init(
    id: UUID = UUID(),
    projectID: Project.ID,
    stepID: Step.ID? = nil,
    name: String,
    quantity: Double = 1,
    unit: String = "",
    priceInCents: Int? = nil,
    shop: String = "",
    purchasedAt: Date? = nil
  ) {
    self.id = id
    self.projectID = projectID
    self.stepID = stepID
    self.name = name
    self.quantity = quantity
    self.unit = unit
    self.priceInCents = priceInCents
    self.shop = shop
    self.purchasedAt = purchasedAt
  }

  public var isPurchased: Bool { purchasedAt != nil }
}
