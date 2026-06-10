import Foundation

/// A case-insensitive dictionary of MIME parameters (e.g., from Content-Type or Content-Disposition).
/// Supports RFC 2231 parameter continuations and charset encoding.
public struct ParameterList: Sendable, Equatable, Sequence {
    /// Lowercased key → original value. Case-insensitive lookup by lowering keys on insert.
    private var storage: [String: String] = [:]
    /// Insertion order of keys (lowercased).
    private var order: [String] = []

    public init() {}

    /// Access a parameter by name (case-insensitive).
    public subscript(name: String) -> String? {
        get { storage[name.lowercased()] }
        set {
            let key = name.lowercased()
            if let newValue {
                if storage[key] == nil { order.append(key) }
                storage[key] = newValue
            } else {
                storage.removeValue(forKey: key)
                order.removeAll(where: { $0 == key })
            }
        }
    }

    public var count: Int { storage.count }
    public var isEmpty: Bool { storage.isEmpty }

    public func makeIterator() -> AnyIterator<(key: String, value: String)> {
        var idx = 0
        return AnyIterator {
            guard idx < self.order.count else { return nil }
            let key = self.order[idx]
            idx += 1
            guard let value = self.storage[key] else { return nil }
            return (key: key, value: value)
        }
    }

    // MARK: - Parsing

    /// Parse a parameter list from a MIME header value (the part after the type/subtype).
    public static func parse(from data: Data, startingAt offset: Int = 0) -> ParameterList {
        data.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else { return ParameterList() }
            let bytes = UnsafeBufferPointer(start: baseAddress.assumingMemoryBound(to: UInt8.self), count: rawBuffer.count)
            return parse(from: bytes, startingAt: offset)
        }
    }

    /// Parse parameters from a byte buffer.
    static func parse(from bytes: UnsafeBufferPointer<UInt8>, startingAt offset: Int = 0) -> ParameterList {
        var result = ParameterList()
        var continuations: [String: [(index: Int, value: String, charset: String?)]] = [:]
        var i = offset

        while i < bytes.count {
            i = ParseUtils.skipCFWS(in: bytes, from: i)
            guard i < bytes.count && bytes[i] == ParseUtils.semicolon else { break }
            i += 1
            i = ParseUtils.skipCFWS(in: bytes, from: i)

            guard let (name, afterName) = ParseUtils.readToken(in: bytes, from: i) else { break }
            i = ParseUtils.skipCFWS(in: bytes, from: afterName)
            guard i < bytes.count && bytes[i] == ParseUtils.equals else { continue }
            i += 1
            i = ParseUtils.skipCFWS(in: bytes, from: i)

            guard let (value, afterValue) = ParseUtils.readTokenOrQuotedString(in: bytes, from: i) else { break }
            i = afterValue

            let lowerName = name.lowercased()
            if lowerName.contains("*") {
                parseRfc2231Parameter(name: lowerName, value: value, into: &continuations, simple: &result)
            } else {
                result[lowerName] = value
            }
        }

        for (baseName, parts) in continuations {
            let sorted = parts.sorted(by: { $0.index < $1.index })
            let combined = sorted.map(\.value).joined()
            if let charset = sorted.first?.charset {
                result[baseName] = decodeRfc2231Value(combined, charset: charset)
            } else {
                result[baseName] = combined
            }
        }

        return result
    }

    private static func parseRfc2231Parameter(
        name: String,
        value: String,
        into continuations: inout [String: [(index: Int, value: String, charset: String?)]],
        simple: inout ParameterList
    ) {
        var cleanName = name
        let isEncoded = cleanName.hasSuffix("*")
        if isEncoded { cleanName = String(cleanName.dropLast()) }

        if let starIdx = cleanName.lastIndex(of: "*"),
           let partIndex = Int(cleanName[cleanName.index(after: starIdx)...]) {
            let baseName = String(cleanName[..<starIdx])
            let charset: String? = (partIndex == 0 && isEncoded) ? extractCharset(from: value) : nil
            let cleanValue = (partIndex == 0 && isEncoded) ? stripCharsetPrefix(from: value) : value
            continuations[baseName, default: []].append((index: partIndex, value: cleanValue, charset: charset))
        } else if isEncoded {
            let charset = extractCharset(from: value)
            let cleanValue = stripCharsetPrefix(from: value)
            simple[cleanName] = decodeRfc2231Value(cleanValue, charset: charset)
        }
    }

    private static func extractCharset(from value: String) -> String? {
        guard let tickIndex = value.firstIndex(of: "'") else { return nil }
        return String(value[..<tickIndex])
    }

    private static func stripCharsetPrefix(from value: String) -> String {
        var ticks = 0
        for (i, c) in value.enumerated() {
            if c == "'" { ticks += 1 }
            if ticks == 2 { return String(value[value.index(value.startIndex, offsetBy: i + 1)...]) }
        }
        return value
    }

    private static func decodeRfc2231Value(_ value: String, charset: String?) -> String {
        var result: [UInt8] = []
        var i = value.startIndex
        while i < value.endIndex {
            if value[i] == "%" {
                // Compute `lo` only after confirming `hi` is a real character:
                // `value.index(after: endIndex)` traps. A bare trailing "%" must
                // fall through and be emitted literally, not crash the parser.
                let hi = value.index(after: i)
                if hi < value.endIndex {
                    let lo = value.index(after: hi)
                    if lo < value.endIndex,
                       let hv = ParseUtils.hexValue(of: UInt8(value[hi].asciiValue ?? 0)),
                       let lv = ParseUtils.hexValue(of: UInt8(value[lo].asciiValue ?? 0)) {
                        result.append(hv << 4 | lv)
                        i = value.index(after: lo)
                        continue
                    }
                }
            }
            if let av = value[i].asciiValue {
                result.append(av)
            }
            i = value.index(after: i)
        }

        if let charset, !charset.isEmpty {
            let encoding = CharsetUtils.encoding(forCharset: charset)
            if let str = String(bytes: result, encoding: encoding) {
                return str
            }
        }
        return String(bytes: result, encoding: .utf8) ?? String(bytes: result, encoding: .ascii) ?? ""
    }
}
