import Foundation

/// A MIME entity of type message/rfc822, containing an embedded email message.
public final class MessagePart: MimeEntity, @unchecked Sendable {
    /// The embedded message.
    public let message: MimeMessage

    public init(
        headers: HeaderList,
        contentType: ContentType,
        contentDisposition: ContentDisposition? = nil,
        message: MimeMessage
    ) {
        self.message = message
        super.init(headers: headers, contentType: contentType, contentDisposition: contentDisposition)
    }
}
