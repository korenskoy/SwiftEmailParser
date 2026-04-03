import Foundation

/// High-level, user-friendly representation of a parsed email message.
///
/// Provides convenient access to common fields with RFC 2047 decoding
/// and smart body/attachment extraction.
///
/// ```swift
/// let email = try EmailMessage(data: rawBytes)
/// print(email.subject ?? "No subject")
/// print(email.from.map(\.formatted).joined(separator: ", "))
/// print(email.textBody ?? "No text content")
/// ```
public struct EmailMessage: Sendable {
    /// The underlying parsed MIME message (for advanced access).
    public let mimeMessage: MimeMessage

    // MARK: - Initialization

    /// Parse raw email data into an EmailMessage.
    public init(data: Data, options: ParserOptions = .default) throws {
        self.mimeMessage = try EmailParser.parse(data: data, options: options)
    }

    /// Wrap an already-parsed MimeMessage.
    public init(mimeMessage: MimeMessage) {
        self.mimeMessage = mimeMessage
    }

    // MARK: - Headers

    /// The decoded Subject.
    public var subject: String? {
        guard let raw = mimeMessage.headers.value(for: .subject) else { return nil }
        return Rfc2047.decode(raw.trimmingCharacters(in: .whitespaces))
    }

    /// The From addresses.
    public var from: [EmailAddress] {
        parseAddresses(for: .from)
    }

    /// The To addresses.
    public var to: [EmailAddress] {
        parseAddresses(for: .to)
    }

    /// The Cc addresses.
    public var cc: [EmailAddress] {
        parseAddresses(for: .cc)
    }

    /// The Bcc addresses.
    public var bcc: [EmailAddress] {
        parseAddresses(for: .bcc)
    }

    /// The Reply-To addresses.
    public var replyTo: [EmailAddress] {
        parseAddresses(for: .replyTo)
    }

    /// The Sender address (distinct from From in some cases).
    public var sender: EmailAddress? {
        guard let raw = mimeMessage.headers.value(for: .sender) else { return nil }
        return AddressParser.parse(raw).allMailboxes.first.map {
            EmailAddress(name: $0.name, address: $0.address)
        }
    }

    /// The parsed Date.
    public var date: Date? {
        guard let raw = mimeMessage.headers.value(for: .date) else { return nil }
        return DateParser.parse(raw.trimmingCharacters(in: .whitespaces))
    }

    /// The Message-ID.
    public var messageId: String? { mimeMessage.messageId }

    /// The In-Reply-To header value.
    public var inReplyTo: String? {
        guard let raw = mimeMessage.headers.value(for: .inReplyTo) else { return nil }
        return raw.trimmingCharacters(in: .whitespaces)
    }

    /// The References header values (message IDs).
    public var references: [String] {
        guard let raw = mimeMessage.headers.value(for: .references) else { return [] }
        return raw.components(separatedBy: .whitespacesAndNewlines)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "<>")) }
            .filter { !$0.isEmpty }
    }

    /// Access any header by name (RFC 2047 decoded).
    public func header(_ name: String) -> String? {
        guard let raw = mimeMessage.headers.first(named: name)?.value else { return nil }
        return Rfc2047.decode(raw.trimmingCharacters(in: .whitespaces))
    }

    // MARK: - Body

    /// The plain text body (first text/plain part found).
    public var textBody: String? {
        findTextPart(in: mimeMessage.body, subtype: "plain")
    }

    /// The HTML body (first text/html part found).
    public var htmlBody: String? {
        findTextPart(in: mimeMessage.body, subtype: "html")
    }

    // MARK: - Attachments

    /// All attachments (parts with Content-Disposition: attachment or filename + non-text type).
    public var attachments: [Attachment] {
        var result: [Attachment] = []
        collectAttachments(from: mimeMessage.body, into: &result)
        return result
    }

    /// Inline attachments (parts with Content-Disposition: inline and Content-ID).
    public var inlineAttachments: [Attachment] {
        attachments.filter(\.isInline)
    }

    /// Whether this message has any attachments.
    public var hasAttachments: Bool {
        !attachments.isEmpty
    }

    // MARK: - Crypto Structure Detection

    /// Whether this message contains a signed part (multipart/signed).
    public var isSigned: Bool {
        containsType(in: mimeMessage.body) { $0.isSigned }
    }

    /// Whether this message contains an encrypted part (multipart/encrypted).
    public var isEncrypted: Bool {
        containsType(in: mimeMessage.body) { $0.isEncrypted }
    }

    // MARK: - Private Helpers

    private func parseAddresses(for id: HeaderId) -> [EmailAddress] {
        guard let raw = mimeMessage.headers.value(for: id) else { return [] }
        let decoded = Rfc2047.decode(raw)
        return AddressParser.parse(decoded).allMailboxes.map {
            EmailAddress(name: $0.name, address: $0.address)
        }
    }

    private func findTextPart(in entity: MimeEntity?, subtype: String) -> String? {
        guard let entity else { return nil }

        if let part = entity as? MimePart {
            if part.contentType.mediaType == "text" && part.contentType.mediaSubtype == subtype {
                return part.textContent
            }
            return nil
        }

        if let multipart = entity as? Multipart {
            if multipart.isAlternative {
                // In alternative, prefer the requested subtype
                for child in multipart.children {
                    if let result = findTextPart(in: child, subtype: subtype) {
                        return result
                    }
                }
                return nil
            }
            // For mixed/related/other, check first matching part
            for child in multipart.children {
                if let result = findTextPart(in: child, subtype: subtype) {
                    return result
                }
            }
            return nil
        }

        if let msgPart = entity as? MessagePart {
            return findTextPart(in: msgPart.message.body, subtype: subtype)
        }

        return nil
    }

    private func collectAttachments(from entity: MimeEntity?, into result: inout [Attachment]) {
        guard let entity else { return }

        if let part = entity as? MimePart {
            if part.isAttachment || (part.contentId != nil && part.contentDisposition?.type.isAttachment != true) {
                result.append(Attachment(from: part))
            }
            return
        }

        if let multipart = entity as? Multipart {
            for child in multipart.children {
                collectAttachments(from: child, into: &result)
            }
            return
        }

        if let msgPart = entity as? MessagePart {
            collectAttachments(from: msgPart.message.body, into: &result)
        }
    }

    private func containsType(in entity: MimeEntity?, check: (ContentType) -> Bool) -> Bool {
        guard let entity else { return false }
        if check(entity.contentType) { return true }
        if let multipart = entity as? Multipart {
            return multipart.children.contains { containsType(in: $0, check: check) }
        }
        if let msgPart = entity as? MessagePart {
            return containsType(in: msgPart.message.body, check: check)
        }
        return false
    }
}
