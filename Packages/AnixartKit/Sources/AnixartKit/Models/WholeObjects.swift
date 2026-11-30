import Foundation

/// A list in which the server may put a bare row id where an object is expected, as
/// with `Embedded`. For previews, where an entry known only by its number has nothing
/// to show: whole objects are kept, bare ids are left out. An object of the wrong
/// shape still fails with its coding path.
@propertyWrapper
public struct WholeObjects<Element: Codable & Hashable & Sendable>: Codable, Hashable, Sendable {
    public var wrappedValue: [Element]?

    public init(wrappedValue: [Element]?) {
        self.wrappedValue = wrappedValue
    }

    private struct Entry: Decodable {
        let object: Element?

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if container.decodeNil() || (try? container.decode(Int.self)) != nil {
                object = nil
            } else {
                object = try container.decode(Element.self)
            }
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        wrappedValue = container.decodeNil() ? nil : try container.decode([Entry].self).compactMap(\.object)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        if let wrappedValue {
            try container.encode(wrappedValue)
        } else {
            try container.encodeNil()
        }
    }
}

// The synthesised `Codable` of a model would otherwise demand the key and write `null`.
extension KeyedDecodingContainer {
    public func decode<Element>(_ type: WholeObjects<Element>.Type, forKey key: Key) throws -> WholeObjects<Element> {
        try decodeIfPresent(type, forKey: key) ?? WholeObjects(wrappedValue: nil)
    }
}

extension KeyedEncodingContainer {
    public mutating func encode<Element>(_ value: WholeObjects<Element>, forKey key: Key) throws {
        try encodeIfPresent(value.wrappedValue, forKey: key)
    }
}
