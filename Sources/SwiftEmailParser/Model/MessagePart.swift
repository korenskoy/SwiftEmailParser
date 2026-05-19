import Foundation

/// A MIME entity of type message/rfc822, containing an embedded email message.
public final class MessagePart: MimeEntity, @unchecked Sendable {
    /// The embedded message.
    public let message: MimeMessage

    /// Raw RFC822 bytes of the embedded message — exposed so callers can
    /// surface message/rfc822 parts as chip-attachments (save as `.eml`).
    public let rawContent: Data

    public init(
        headers: HeaderList,
        contentType: ContentType,
        contentDisposition: ContentDisposition? = nil,
        message: MimeMessage,
        rawContent: Data = Data()
    ) {
        self.message = message
        self.rawContent = rawContent
        super.init(headers: headers, contentType: contentType, contentDisposition: contentDisposition)
    }
}
