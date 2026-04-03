/// Content-Transfer-Encoding values as defined in RFC 2045 §6.
public enum ContentEncoding: String, Sendable, Equatable, Hashable {
    case sevenBit = "7bit"
    case eightBit = "8bit"
    case binary = "binary"
    case base64 = "base64"
    case quotedPrintable = "quoted-printable"
    case uuEncode = "x-uuencode"

    /// Parse a Content-Transfer-Encoding header value, defaulting to `.sevenBit` for unknown values.
    public init(parsing value: String) {
        let lower = value.trimmingCharacters(in: .whitespaces).lowercased()
        switch lower {
        case "7bit": self = .sevenBit
        case "8bit": self = .eightBit
        case "binary": self = .binary
        case "base64": self = .base64
        case "quoted-printable": self = .quotedPrintable
        case "x-uuencode", "x-uue", "uuencode", "uue": self = .uuEncode
        default: self = .sevenBit
        }
    }
}
