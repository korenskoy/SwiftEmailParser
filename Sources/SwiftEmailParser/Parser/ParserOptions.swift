import Foundation

/// Configuration options for the MIME parser.
public struct ParserOptions: Sendable {
    /// Maximum nesting depth for multipart messages. Default: 30.
    public var maxNestingDepth: Int

    /// Maximum number of MIME parts in a single message. Default: 300.
    public var maxPartCount: Int

    /// Maximum header line length in bytes. Default: 65536 (64KB).
    public var maxHeaderLength: Int

    /// Maximum total size of all headers combined. Default: 1MB.
    public var maxTotalHeaderSize: Int

    /// Whether to use strict RFC compliance. Default: false (lenient).
    public var strict: Bool

    /// Default charset to assume when none is specified. Default: "utf-8".
    public var defaultCharset: String

    public init(
        maxNestingDepth: Int = 30,
        maxPartCount: Int = 300,
        maxHeaderLength: Int = 65536,
        maxTotalHeaderSize: Int = 1_048_576,
        strict: Bool = false,
        defaultCharset: String = "utf-8"
    ) {
        self.maxNestingDepth = maxNestingDepth
        self.maxPartCount = maxPartCount
        self.maxHeaderLength = maxHeaderLength
        self.maxTotalHeaderSize = maxTotalHeaderSize
        self.strict = strict
        self.defaultCharset = defaultCharset
    }

    /// Default parser options (lenient parsing).
    public static let `default` = ParserOptions()

    /// Strict parser options (RFC-compliant).
    public static let strict = ParserOptions(strict: true)
}
