import StructuredQueries

public protocol StoredEnum: RawRepresentable<String>, QueryBindable, Codable, CaseIterable, Hashable, Sendable {
  static var fallback: Self { get }
}

extension StoredEnum {
  public init(decoder: inout some QueryDecoder) throws {
    self = Self(rawValue: try String(decoder: &decoder)) ?? .fallback
  }

  public init(from decoder: any Decoder) throws {
    self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .fallback
  }
}
