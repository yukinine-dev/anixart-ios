import Foundation

/// The server writes an object once per response and every later mention of it as the
/// number from its `@id` key (Jackson object identity). That number is not the row id:
/// read as one it names some other release and leaves the title unknown.
///
/// Before decoding, the numbers under `release`, `collection` and `article` are replaced
/// by the objects they point at. Each kind numbers its own objects, so each is looked up
/// among objects carrying a key only that kind has.
enum ObjectReferences {
    private static let markers = ["release": "title_ru", "collection": "favorites_count", "article": "payload"]

    static func resolved(_ data: Data) -> Data {
        guard hasBareReference(data),
              let root = try? JSONSerialization.jsonObject(with: data) else { return data }
        var objects: [String: [Int: [String: Any]]] = [:]
        collect(root, into: &objects)
        var changed = false
        let result = replacing(root, using: objects, changed: &changed)
        guard changed, JSONSerialization.isValidJSONObject(result),
              let encoded = try? JSONSerialization.data(withJSONObject: result) else { return data }
        return encoded
    }

    /// Most responses have no such number and are decoded as they came.
    private static func hasBareReference(_ data: Data) -> Bool {
        for key in markers.keys {
            let needle = Data("\"\(key)\":".utf8)
            var start = data.startIndex
            while let found = data.range(of: needle, in: start..<data.endIndex) {
                if found.upperBound < data.endIndex, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(data[found.upperBound]) {
                    return true
                }
                start = found.upperBound
            }
        }
        return false
    }

    private static func collect(_ node: Any, into objects: inout [String: [Int: [String: Any]]]) {
        if let dictionary = node as? [String: Any] {
            if let reference = dictionary["@id"] as? Int {
                for (kind, marker) in markers where dictionary[marker] != nil {
                    objects[kind, default: [:]][reference] = dictionary
                }
            }
            for value in dictionary.values { collect(value, into: &objects) }
        } else if let array = node as? [Any] {
            for value in array { collect(value, into: &objects) }
        }
    }

    private static func replacing(_ node: Any, using objects: [String: [Int: [String: Any]]], changed: inout Bool) -> Any {
        if let dictionary = node as? [String: Any] {
            var result = dictionary
            for (key, value) in dictionary {
                if markers[key] != nil, let reference = value as? Int, let object = objects[key]?[reference] {
                    result[key] = object
                    changed = true
                } else if value is [String: Any] || value is [Any] {
                    result[key] = replacing(value, using: objects, changed: &changed)
                }
            }
            return result
        }
        if let array = node as? [Any] {
            return array.map { replacing($0, using: objects, changed: &changed) }
        }
        return node
    }
}
