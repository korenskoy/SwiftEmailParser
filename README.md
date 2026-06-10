# SwiftEmailParser

A Swift 6 library for parsing RFC 5322 / MIME email messages. Zero dependencies, `Sendable`-safe.

## Requirements

- **Swift:** 6.3+
- **macOS:** 15+

## Installation

Add the package to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/korenskoy/SwiftEmailParser", from: "1.0.0"),
],
targets: [
    .target(
        name: "YourTarget",
        dependencies: ["SwiftEmailParser"]
    ),
]
```

## Quick Start

```swift
import SwiftEmailParser

let data = try Data(contentsOf: URL(fileURLWithPath: "message.eml"))

// High-level API (recommended)
let email = try EmailMessage(data: data)
print(email.subject ?? "No subject")
print(email.from.map(\.formatted).joined(separator: ", "))
print(email.textBody ?? "")

for attachment in email.attachments {
    print("\(attachment.filename ?? "unnamed") — \(attachment.size) bytes")
}

// Low-level API — full MIME tree access
let mime = try EmailParser.parse(data: data)
print(mime.contentType.mimeType) // e.g. "multipart/mixed"
```

## Features

- Parses RFC 5322 headers, RFC 2045/2046 MIME structure, RFC 2047 encoded-words
- Handles `multipart/*`, `message/rfc822`, inline and attached parts
- Decodes Base64, Quoted-Printable, and 8-bit bodies; charset conversion via `Foundation`
- Configurable safety limits (nesting depth, part count, header sizes) — safe against hostile inputs
- Pure Swift, no Objective-C bridging, no third-party dependencies

## API Reference

See [API.md](API.md) for the full public API reference.

## Architecture

See [ARCHITECTURE.md](ARCHITECTURE.md) for implementation notes (Russian).

## License

MIT — see [LICENSE](LICENSE).

Test fixtures in `Tests/SwiftEmailParserTests/Resources/` are sourced from multiple open-source projects under their respective licenses — see [Tests/SwiftEmailParserTests/Resources/THIRD_PARTY_LICENSES.md](Tests/SwiftEmailParserTests/Resources/THIRD_PARTY_LICENSES.md).
