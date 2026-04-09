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
}
