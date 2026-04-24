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
    /// When Content-Type declares no charset (or decoding against it fails)
    /// and the bytes are 8-bit, fall back to `CharsetDetector` — matching
    /// Thunderbird's `MimeInlineText_open_dam` which runs `MIME_detect_charset`
    /// on the body when no charset is declared (e.g. legacy Russian mailers
    /// such as APEHA.ru that emit raw CP1251 without Content-Type).
    public var textContent: String? {
        let data = content
        if let charset = contentType.charset, !charset.isEmpty {
            let enc = CharsetUtils.encoding(forCharset: charset)
            if let str = String(data: data, encoding: enc) { return str }
        }
        if let utf8 = String(data: data, encoding: .utf8) { return utf8 }
        if let detected = CharsetDetector.decode(data) { return detected }
        return String(data: data, encoding: .windowsCP1252)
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
