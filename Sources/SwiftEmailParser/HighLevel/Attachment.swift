import Foundation

/// A convenient representation of an email attachment.
public struct Attachment: Sendable {
    /// The filename, if available.
    public let filename: String?

    /// The MIME type (e.g., "application/pdf").
    public let mimeType: String

    /// The decoded attachment data.
    public let data: Data

    /// The Content-ID (for inline attachments referenced by cid: URLs).
    public let contentId: String?

    /// Whether this attachment is inline (Content-Disposition: inline with Content-ID).
    public let isInline: Bool

    /// The size of the decoded data in bytes.
    public var size: Int { data.count }

    init(from part: MimePart) {
        if let raw = part.filename {
            self.filename = Rfc2047.decode(raw)
        } else {
            self.filename = nil
        }
        self.mimeType = part.contentType.mimeType
        self.data = part.content
        self.contentId = part.contentId
        self.isInline = part.contentId != nil && part.contentDisposition?.type.isAttachment != true
    }

    /// Build a chip-style attachment from an embedded message/rfc822 part.
    /// The raw RFC822 bytes become a savable/openable `.eml` file; the inner
    /// Subject (RFC 2047-decoded) provides a human-readable filename when no
    /// explicit one was supplied.
    init(from msgPart: MessagePart) {
        let explicit = msgPart.contentDisposition?.filename ?? msgPart.contentType.name
        let resolved: String
        if let raw = explicit, !raw.isEmpty {
            resolved = Rfc2047.decode(raw)
        } else if let rawSubject = msgPart.message.rawSubject,
                  !rawSubject.isEmpty {
            resolved = Rfc2047.decode(rawSubject)
        } else {
            resolved = "forwarded"
        }
        let withExtension = resolved.lowercased().hasSuffix(".eml")
            ? resolved
            : resolved + ".eml"
        self.filename = withExtension
        self.mimeType = "message/rfc822"
        self.data = msgPart.rawContent
        self.contentId = nil
        self.isInline = false
    }
}
