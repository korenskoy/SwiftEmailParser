import Foundation

/// Parsed Content-Type header value (RFC 2045).
/// Example: `text/plain; charset="utf-8"; name="file.txt"`
public struct ContentType: Sendable, Equatable {
    /// The media type (e.g., "text", "multipart", "application"). Always lowercased.
    public var mediaType: String

    /// The media subtype (e.g., "plain", "html", "mixed"). Always lowercased.
    public var mediaSubtype: String

    /// Parameters (e.g., charset, boundary, name).
    public var parameters: ParameterList

    /// The full MIME type string (e.g., "text/plain").
    public var mimeType: String { "\(mediaType)/\(mediaSubtype)" }

    /// The charset parameter value, if present.
    public var charset: String? {
        get { parameters["charset"] }
        set { parameters["charset"] = newValue }
    }

    /// The boundary parameter for multipart types.
    public var boundary: String? {
        get { parameters["boundary"] }
        set { parameters["boundary"] = newValue }
    }

    /// The name parameter.
    public var name: String? {
        get { parameters["name"] }
        set { parameters["name"] = newValue }
    }

    public init(mediaType: String = "text", mediaSubtype: String = "plain", parameters: ParameterList = ParameterList()) {
        self.mediaType = mediaType.lowercased()
        self.mediaSubtype = mediaSubtype.lowercased()
        self.parameters = parameters
    }

    /// Whether this is a multipart/* type.
    public var isMultipart: Bool { mediaType == "multipart" }

    /// Whether this is a message/rfc822 type.
    public var isMessage: Bool { mediaType == "message" && mediaSubtype == "rfc822" }

    /// Whether this is a text/* type.
    public var isText: Bool { mediaType == "text" }

    /// Whether this represents a signed message (multipart/signed).
    public var isSigned: Bool { mediaType == "multipart" && mediaSubtype == "signed" }

    /// Whether this represents an encrypted message (multipart/encrypted).
    public var isEncrypted: Bool { mediaType == "multipart" && mediaSubtype == "encrypted" }

    /// Whether this is an S/MIME entity.
    public var isSMime: Bool {
        mediaType == "application" && (mediaSubtype == "pkcs7-mime" || mediaSubtype == "x-pkcs7-mime")
    }

    /// Whether this is a PGP encrypted entity.
    public var isPGPEncrypted: Bool {
        mediaType == "application" && mediaSubtype == "pgp-encrypted"
    }

    /// Default Content-Type: text/plain; charset=us-ascii
    public static let `default` = ContentType(mediaType: "text", mediaSubtype: "plain")

    // MARK: - Parsing

    /// Parse a Content-Type header value string.
    public static func parse(_ value: String) -> ContentType {
        parse(Data(value.utf8))
    }

    /// Parse a Content-Type from raw bytes.
    public static func parse(_ data: Data) -> ContentType {
        data.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else { return .default }
            let bytes = UnsafeBufferPointer(start: baseAddress.assumingMemoryBound(to: UInt8.self), count: rawBuffer.count)
            return parse(bytes)
        }
    }

    static func parse(_ bytes: UnsafeBufferPointer<UInt8>) -> ContentType {
        var i = ParseUtils.skipCFWS(in: bytes, from: 0)

        // Read media type
        guard let (mediaType, afterType) = ParseUtils.readToken(in: bytes, from: i) else {
            return .default
        }
        i = afterType

        // Skip /
        i = ParseUtils.skipCFWS(in: bytes, from: i)
        guard i < bytes.count && bytes[i] == 0x2F /* / */ else {
            return ContentType(mediaType: mediaType)
        }
        i += 1
        i = ParseUtils.skipCFWS(in: bytes, from: i)

        // Read subtype
        guard let (mediaSubtype, afterSubtype) = ParseUtils.readToken(in: bytes, from: i) else {
            return ContentType(mediaType: mediaType)
        }
        i = afterSubtype

        // Parse parameters
        let params = ParameterList.parse(from: bytes, startingAt: i)

        return ContentType(mediaType: mediaType, mediaSubtype: mediaSubtype, parameters: params)
    }
}
