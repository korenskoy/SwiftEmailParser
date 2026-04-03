import Foundation

/// Parsed Content-Disposition header value (RFC 2183).
/// Example: `attachment; filename="report.pdf"; size=12345`
public struct ContentDisposition: Sendable, Equatable {
    /// The disposition type: "inline" or "attachment".
    public var type: DispositionType

    /// Parameters (e.g., filename, size, creation-date).
    public var parameters: ParameterList

    public enum DispositionType: Sendable, Equatable {
        case inline
        case attachment
        case other(String)

        public init(parsing value: String) {
            switch value.lowercased() {
            case "inline": self = .inline
            case "attachment": self = .attachment
            default: self = .other(value.lowercased())
            }
        }

        public var isAttachment: Bool {
            if case .attachment = self { return true }
            return false
        }

        public var isInline: Bool {
            if case .inline = self { return true }
            return false
        }
    }

    /// The filename parameter, if present.
    public var filename: String? {
        get { parameters["filename"] }
        set { parameters["filename"] = newValue }
    }

    /// The size parameter, if present.
    public var size: Int? {
        guard let value = parameters["size"] else { return nil }
        return Int(value)
    }

    /// The creation-date parameter, if present.
    public var creationDate: String? { parameters["creation-date"] }

    /// The modification-date parameter, if present.
    public var modificationDate: String? { parameters["modification-date"] }

    public init(type: DispositionType = .attachment, parameters: ParameterList = ParameterList()) {
        self.type = type
        self.parameters = parameters
    }

    // MARK: - Parsing

    /// Parse a Content-Disposition header value string.
    public static func parse(_ value: String) -> ContentDisposition {
        parse(Data(value.utf8))
    }

    /// Parse a Content-Disposition from raw bytes.
    public static func parse(_ data: Data) -> ContentDisposition {
        data.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else {
                return ContentDisposition(type: .attachment)
            }
            let bytes = UnsafeBufferPointer(start: baseAddress.assumingMemoryBound(to: UInt8.self), count: rawBuffer.count)
            return parse(bytes)
        }
    }

    static func parse(_ bytes: UnsafeBufferPointer<UInt8>) -> ContentDisposition {
        var i = ParseUtils.skipCFWS(in: bytes, from: 0)

        guard let (typeStr, afterType) = ParseUtils.readToken(in: bytes, from: i) else {
            return ContentDisposition(type: .attachment)
        }
        i = afterType

        let params = ParameterList.parse(from: bytes, startingAt: i)

        return ContentDisposition(type: DispositionType(parsing: typeStr), parameters: params)
    }
}
