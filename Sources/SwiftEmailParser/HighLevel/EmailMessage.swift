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
    /// Works directly on the raw header bytes so that legacy 8-bit headers
    /// (e.g. CP1251 from APEHA.ru with no `Content-Type`) survive — they
    /// would otherwise be discarded by `Header.value`'s UTF-8/ASCII gate.
    public var subject: String? {
        guard let rawValue = mimeMessage.headers[.subject]?.rawValue else { return nil }
        let trimmed = trimAsciiWhitespace(rawValue)
        guard !trimmed.isEmpty else { return nil }
        return Rfc2047.decode(trimmed, fallbackCharset: effectiveBodyCharset())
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
        guard let rawValue = mimeMessage.headers.first(named: name)?.rawValue else { return nil }
        let trimmed = trimAsciiWhitespace(rawValue)
        guard !trimmed.isEmpty else { return nil }
        return Rfc2047.decode(trimmed, fallbackCharset: effectiveBodyCharset())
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
        guard let rawValue = mimeMessage.headers[id]?.rawValue else { return [] }
        let decoded = Rfc2047.decode(rawValue, fallbackCharset: effectiveBodyCharset())
        return AddressParser.parse(decoded).allMailboxes.map {
            EmailAddress(name: $0.name, address: $0.address)
        }
    }

    /// Walk the body tree and return the `charset` parameter of the first
    /// `text/*` part that declares one. Used as Thunderbird-style fallback
    /// charset for headers whose bytes are not wrapped in encoded-words.
    /// Returns nil if no `text/*` part declares a charset — callers then fall
    /// back to `CharsetDetector`.
    private func effectiveBodyCharset() -> String? {
        findBodyCharset(in: mimeMessage.body)
    }

    private func findBodyCharset(in entity: MimeEntity?) -> String? {
        guard let entity else { return nil }
        if let part = entity as? MimePart {
            if part.contentType.mediaType == "text",
               let cs = part.contentType.charset, !cs.isEmpty {
                return cs
            }
            return nil
        }
        if let multipart = entity as? Multipart {
            for child in multipart.children {
                if let cs = findBodyCharset(in: child) { return cs }
            }
            return nil
        }
        if let msgPart = entity as? MessagePart {
            return findBodyCharset(in: msgPart.message.body)
        }
        return nil
    }

    /// Trim leading/trailing ASCII whitespace (SP, HTAB, CR, LF) from raw header
    /// bytes without assuming any text encoding.
    private func trimAsciiWhitespace(_ data: Data) -> Data {
        var start = data.startIndex
        var end = data.endIndex
        while start < end, isAsciiWhitespace(data[start]) { start = data.index(after: start) }
        while end > start, isAsciiWhitespace(data[data.index(before: end)]) {
            end = data.index(before: end)
        }
        return data[start..<end]
    }

    private func isAsciiWhitespace(_ b: UInt8) -> Bool {
        b == 0x20 || b == 0x09 || b == 0x0D || b == 0x0A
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

        // message/rfc822 is surfaced as a chip-attachment (RFC 2046 §5.2.1),
        // so its inner body must NOT bleed into the outer message's body.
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
            // Surface the embedded message itself as a chip; do not descend
            // into it (its inner parts belong to that message, not this one).
            result.append(Attachment(from: msgPart))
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
