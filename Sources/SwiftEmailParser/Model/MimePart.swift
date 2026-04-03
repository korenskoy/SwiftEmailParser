import Foundation

/// A leaf MIME entity containing actual content (text, image, attachment, etc.).
public final class MimePart: MimeEntity, @unchecked Sendable {
    /// The Content-Transfer-Encoding of this part.
    public let encoding: ContentEncoding

    /// The raw (possibly encoded) content bytes.
    public let rawContent: Data

    /// The decoded content bytes (base64/QP decoded).
    /// Lazily computed and cached.
    public private(set) lazy var content: Data = MimePart.decode(rawContent, encoding: encoding)

    /// Decode the content as a string using the charset from Content-Type.
    /// Falls back to UTF-8, then ISO-8859-1.
    public var textContent: String? {
        let data = content
        if let charset = contentType.charset {
            let enc = CharsetUtils.encoding(forCharset: charset)
            if let str = String(data: data, encoding: enc) { return str }
        }
        // Fallback chain
        return String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1)
    }

    /// The filename, from Content-Disposition or Content-Type name parameter.
    public var filename: String? {
        contentDisposition?.filename ?? contentType.name
    }

    /// Whether this part is an attachment (has disposition=attachment or has a filename).
    public var isAttachment: Bool {
        if let disp = contentDisposition, disp.type.isAttachment { return true }
        if filename != nil && contentType.mediaType != "text" { return true }
        return false
    }

    public init(
        headers: HeaderList,
        contentType: ContentType,
        contentDisposition: ContentDisposition? = nil,
        encoding: ContentEncoding = .sevenBit,
        rawContent: Data = Data()
    ) {
        self.encoding = encoding
        self.rawContent = rawContent
        super.init(headers: headers, contentType: contentType, contentDisposition: contentDisposition)
    }

    // MARK: - Decoding

    private static func decode(_ data: Data, encoding: ContentEncoding) -> Data {
        switch encoding {
        case .base64:
            return Base64Decoder.decode(data)
        case .quotedPrintable:
            return QuotedPrintableDecoder.decode(data)
        case .sevenBit, .eightBit, .binary:
            return data
        case .uuEncode:
            return data // TODO: implement UU decoding
        }
    }
}
