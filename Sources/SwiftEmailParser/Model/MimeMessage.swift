import Foundation

/// A parsed MIME email message (RFC 5322 + RFC 2045-2049).
public final class MimeMessage: Sendable {
    /// The message headers.
    public let headers: HeaderList

    /// The message body — a MimePart, Multipart, or MessagePart.
    public let body: MimeEntity?

    public init(headers: HeaderList = HeaderList(), body: MimeEntity? = nil) {
        self.headers = headers
        self.body = body
    }

    // MARK: - Convenience Header Access

    /// Raw Subject header value (not RFC 2047 decoded — use EmailMessage for decoded access).
    public var rawSubject: String? { headers.value(for: .subject) }

    /// Raw From header value.
    public var rawFrom: String? { headers.value(for: .from) }

    /// Raw To header value.
    public var rawTo: String? { headers.value(for: .to) }

    /// Raw Cc header value.
    public var rawCc: String? { headers.value(for: .cc) }

    /// Raw Bcc header value.
    public var rawBcc: String? { headers.value(for: .bcc) }

    /// Raw Date header value.
    public var rawDate: String? { headers.value(for: .date) }

    /// Message-ID header value.
    public var messageId: String? {
        guard let value = headers.value(for: .messageId) else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("<") && trimmed.hasSuffix(">") {
            return String(trimmed.dropFirst().dropLast())
        }
        return trimmed
    }

    /// In-Reply-To header value.
    public var inReplyTo: String? { headers.value(for: .inReplyTo) }

    /// References header value.
    public var rawReferences: String? { headers.value(for: .references) }

    /// The Content-Type of the body, or default text/plain.
    public var contentType: ContentType {
        body?.contentType ?? .default
    }

    /// MIME-Version header value.
    public var mimeVersion: String? { headers.value(for: .mimeVersion) }
}
