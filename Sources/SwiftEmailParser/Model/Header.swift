import Foundation

/// Well-known header field identifiers.
public enum HeaderId: String, Sendable, CaseIterable {
    case mimeVersion = "mime-version"
    case contentType = "content-type"
    case contentTransferEncoding = "content-transfer-encoding"
    case contentDisposition = "content-disposition"
    case contentId = "content-id"
    case contentDescription = "content-description"
    case contentLocation = "content-location"
    case subject = "subject"
    case from = "from"
    case to = "to"
    case cc = "cc"
    case bcc = "bcc"
    case replyTo = "reply-to"
    case sender = "sender"
    case date = "date"
    case messageId = "message-id"
    case inReplyTo = "in-reply-to"
    case references = "references"
    case returnPath = "return-path"
    case received = "received"
    case dkimSignature = "dkim-signature"
    case listUnsubscribe = "list-unsubscribe"
    case listId = "list-id"

    public init?(fieldName: String) {
        self.init(rawValue: fieldName.lowercased())
    }
}

/// A single email header field (e.g., "Subject: Hello World").
public struct Header: Sendable, Equatable {
    /// The well-known header ID, if recognized.
    public let id: HeaderId?

    /// The raw field name as it appeared in the message (original casing).
    public let field: String

    /// The raw bytes of the header value (after the colon, unfolded).
    public let rawValue: Data

    /// The decoded text value of the header (after unfolding and trimming).
    public var value: String {
        // Try UTF-8 first, then ASCII (lossy)
        String(data: rawValue, encoding: .utf8)
            ?? String(data: rawValue, encoding: .ascii)
            ?? ""
    }

    public init(field: String, rawValue: Data) {
        self.field = field
        self.id = HeaderId(fieldName: field)
        self.rawValue = rawValue
    }

    public init(field: String, value: String) {
        self.field = field
        self.id = HeaderId(fieldName: field)
        self.rawValue = Data(value.utf8)
    }

    /// The field name lowercased for comparison.
    public var fieldLower: String { field.lowercased() }
}
