import Foundation

/// One quality setting applied to the variants of a stream.
public enum StreamQualityPick {
    /// «Спрашивать».
    public static let ask = -1
    /// «Максимально доступное».
    public static let highest = 0
    /// «Минимально доступное»: no picture is one line tall, so it ends at the lowest.
    public static let lowest = 1

    /// The tallest variant not above `wanted`; the shortest known one when all are
    /// above it. «Спрашивать» without an answer takes the tallest.
    public static func pick(_ variants: [StreamVariant], wanted: Int) -> StreamVariant? {
        let sorted = variants.sorted { ($0.height ?? 0) > ($1.height ?? 0) }
        guard wanted > 0 else { return sorted.first }
        let known = sorted.filter { ($0.height ?? 0) > 0 }
        return known.first { ($0.height ?? 0) <= wanted } ?? known.last ?? sorted.first
    }
}
