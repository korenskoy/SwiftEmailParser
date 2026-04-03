import Foundation

/// Main entry point for parsing email messages.
///
/// ```swift
/// let message = try EmailParser.parse(data: rawEmailBytes)
/// ```
public enum EmailParser {
    /// Parse raw email data (RFC 5322 / MIME) into a MimeMessage.
    ///
    /// - Parameters:
    ///   - data: Raw email bytes (e.g., from an .eml file or IMAP FETCH).
    ///   - options: Parser configuration (limits, strictness). Defaults to lenient parsing.
    /// - Returns: A parsed `MimeMessage` with headers and body tree.
    /// - Throws: `MimeParserError` on invalid or oversized input.
    public static func parse(data: Data, options: ParserOptions = .default) throws -> MimeMessage {
        try MimeParser.parse(data: data, options: options)
    }
}
