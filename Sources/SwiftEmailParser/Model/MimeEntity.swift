import Foundation

/// Base class for all MIME entities (parts, multipart containers, embedded messages).
/// Mirrors MimeKit's MimeEntity: headers + content type + disposition.
public class MimeEntity: @unchecked Sendable {
    /// The headers of this entity.
    public let headers: HeaderList

    /// The parsed Content-Type.
    public let contentType: ContentType

    /// The parsed Content-Disposition, if present.
    public let contentDisposition: ContentDisposition?

    /// The Content-ID header value, if present.
    public var contentId: String? {
        guard let value = headers.value(for: .contentId) else { return nil }
        // Strip angle brackets: <id@domain> → id@domain
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("<") && trimmed.hasSuffix(">") {
            return String(trimmed.dropFirst().dropLast())
        }
        return trimmed
    }

    /// The Content-Description header value, if present.
    public var contentDescription: String? {
        headers.value(for: .contentDescription)
    }

    /// The Content-Location header value, if present.
    public var contentLocation: String? {
        headers.value(for: .contentLocation)
    }

    public init(headers: HeaderList, contentType: ContentType, contentDisposition: ContentDisposition? = nil) {
        self.headers = headers
        self.contentType = contentType
        self.contentDisposition = contentDisposition
    }
}
