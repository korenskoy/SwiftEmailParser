# SwiftEmailParser API Reference

Swift 6 library for parsing RFC 5322 / MIME email messages. Zero dependencies, `Sendable`-safe.

**Platform:** macOS 15+  
**Swift:** 6.3+  
**Import:** `import SwiftEmailParser`

---

## Quick Start

```swift
import SwiftEmailParser

// Parse raw .eml / IMAP FETCH data
let data = try Data(contentsOf: URL(fileURLWithPath: "message.eml"))

// High-level API (recommended)
let email = try EmailMessage(data: data)
print(email.subject ?? "No subject")
print(email.from.map(\.formatted).joined(separator: ", "))
print(email.textBody ?? "")

for attachment in email.attachments {
    print("\(attachment.filename ?? "unnamed") — \(attachment.size) bytes")
}

// Low-level API (full MIME tree access)
let mime = try EmailParser.parse(data: data)
print(mime.contentType.mimeType) // e.g. "multipart/mixed"
```

---

## High-Level API

### `EmailMessage`

The primary type for working with parsed emails. Wraps `MimeMessage` and provides decoded, convenient access to all common fields.

```swift
public struct EmailMessage: Sendable
```

#### Initialization

```swift
// From raw bytes
let email = try EmailMessage(data: rawBytes)

// With custom parser options
let email = try EmailMessage(data: rawBytes, options: .strict)

// From an already-parsed MimeMessage
let email = EmailMessage(mimeMessage: mime)
```

#### Headers

| Property | Type | Description |
|----------|------|-------------|
| `subject` | `String?` | Decoded subject (RFC 2047) |
| `from` | `[EmailAddress]` | Sender addresses |
| `to` | `[EmailAddress]` | Recipient addresses |
| `cc` | `[EmailAddress]` | CC addresses |
| `bcc` | `[EmailAddress]` | BCC addresses |
| `replyTo` | `[EmailAddress]` | Reply-To addresses |
| `sender` | `EmailAddress?` | Sender (distinct from From) |
| `date` | `Date?` | Parsed date |
| `messageId` | `String?` | Message-ID (without angle brackets) |
| `inReplyTo` | `String?` | In-Reply-To value |
| `references` | `[String]` | Referenced message IDs |

```swift
// Access any header by name (RFC 2047 decoded)
let priority = email.header("X-Priority")
```

#### Body

| Property | Type | Description |
|----------|------|-------------|
| `textBody` | `String?` | First `text/plain` part (charset-decoded) |
| `htmlBody` | `String?` | First `text/html` part (charset-decoded) |

The search is MIME-aware: in `multipart/alternative` it looks for the requested subtype; in `multipart/mixed` or `multipart/related` it recurses into children.

#### Attachments

| Property / Method | Type | Description |
|-------------------|------|-------------|
| `attachments` | `[Attachment]` | All attachments |
| `inlineAttachments` | `[Attachment]` | Inline attachments (with Content-ID) |
| `hasAttachments` | `Bool` | Whether any attachments exist |

#### Crypto Detection

| Property | Type | Description |
|----------|------|-------------|
| `isSigned` | `Bool` | Contains `multipart/signed` |
| `isEncrypted` | `Bool` | Contains `multipart/encrypted` |

#### Underlying MIME Access

```swift
// Full MIME tree available via:
email.mimeMessage  // MimeMessage
```

---

### `EmailAddress`

```swift
public struct EmailAddress: Sendable, Equatable, Hashable
```

| Property | Type | Description |
|----------|------|-------------|
| `name` | `String?` | Display name (e.g. `"John Doe"`) |
| `address` | `String` | Email address (e.g. `"john@example.com"`) |
| `formatted` | `String` | `"John Doe <john@example.com>"` or just `"john@example.com"` |

```swift
let addr = EmailAddress(name: "Alice", address: "alice@example.com")
print(addr.formatted) // "Alice <alice@example.com>"
```

---

### `Attachment`

```swift
public struct Attachment: Sendable
```

| Property | Type | Description |
|----------|------|-------------|
| `filename` | `String?` | Filename from headers |
| `mimeType` | `String` | MIME type (e.g. `"application/pdf"`) |
| `data` | `Data` | Decoded binary content |
| `contentId` | `String?` | Content-ID for inline refs (`cid:` URLs) |
| `isInline` | `Bool` | `true` if inline with Content-ID |
| `size` | `Int` | Decoded data size in bytes |

---

## Low-Level API

### `EmailParser`

Entry point for parsing. Returns a `MimeMessage` with the full MIME tree.

```swift
public enum EmailParser {
    public static func parse(data: Data, options: ParserOptions = .default) throws -> MimeMessage
}
```

Throws `MimeParserError` on invalid input.

---

### `MimeMessage`

The root of a parsed email. Contains headers and a body tree.

```swift
public final class MimeMessage: Sendable
```

| Property | Type | Description |
|----------|------|-------------|
| `headers` | `HeaderList` | All message headers |
| `body` | `MimeEntity?` | Root body entity (`MimePart`, `Multipart`, or `MessagePart`) |
| `contentType` | `ContentType` | Content-Type of the body |
| `messageId` | `String?` | Message-ID (cleaned) |
| `mimeVersion` | `String?` | MIME-Version |
| `rawSubject` | `String?` | Raw subject (not RFC 2047 decoded) |
| `rawFrom` | `String?` | Raw From value |
| `rawTo` | `String?` | Raw To value |
| `rawDate` | `String?` | Raw Date value |

---

### `MimeEntity` (base class)

Base class for all MIME entities.

```swift
public class MimeEntity: Sendable
```

| Property | Type | Description |
|----------|------|-------------|
| `headers` | `HeaderList` | Entity headers |
| `contentType` | `ContentType` | Parsed Content-Type |
| `contentDisposition` | `ContentDisposition?` | Parsed Content-Disposition |
| `contentId` | `String?` | Content-ID (without angle brackets) |
| `contentDescription` | `String?` | Content-Description |
| `contentLocation` | `String?` | Content-Location |

Concrete subclasses: `MimePart`, `Multipart`, `MessagePart`.

---

### `MimePart`

A leaf entity containing actual content (text, image, binary, etc.).

```swift
public final class MimePart: MimeEntity
```

| Property | Type | Description |
|----------|------|-------------|
| `encoding` | `ContentEncoding` | Transfer encoding (base64, QP, etc.) |
| `rawContent` | `Data` | Raw encoded bytes |
| `content` | `Data` | Decoded bytes (lazy, cached) |
| `textContent` | `String?` | Content decoded as string using charset |
| `filename` | `String?` | From Content-Disposition or Content-Type name |
| `isAttachment` | `Bool` | Has `disposition=attachment` or filename on non-text type |

```swift
if let part = mime.body as? MimePart {
    print(part.textContent ?? "binary content")
}
```

---

### `Multipart`

A container with child entities separated by MIME boundaries.

```swift
public final class Multipart: MimeEntity
```

| Property | Type | Description |
|----------|------|-------------|
| `children` | `[MimeEntity]` | Child entities |
| `boundary` | `String?` | Boundary string |
| `preamble` | `String?` | Text before first boundary |
| `epilogue` | `String?` | Text after closing boundary |
| `isAlternative` | `Bool` | `multipart/alternative` |
| `isRelated` | `Bool` | `multipart/related` |
| `isMixed` | `Bool` | `multipart/mixed` |
| `allParts` | `[MimePart]` | All leaf parts (recursive) |

```swift
if let multi = mime.body as? Multipart {
    for child in multi.children {
        print(child.contentType.mimeType)
    }
    // Or get all leaf parts flat:
    let leaves = multi.allParts
}
```

---

### `MessagePart`

An embedded `message/rfc822` entity.

```swift
public final class MessagePart: MimeEntity
```

| Property | Type | Description |
|----------|------|-------------|
| `message` | `MimeMessage` | The embedded message |

---

### `HeaderList`

Ordered collection of headers. Conforms to `Sequence`.

```swift
public struct HeaderList: Sendable, Equatable, Sequence
```

```swift
// By known ID
let subject = headers.value(for: .subject)
let allReceived = headers.all(id: .received)

// By arbitrary name (case-insensitive)
let custom = headers.first(named: "X-Mailer")?.value
let all = headers.all(named: "Received")

// By index
let first = headers[0]

// Iterate
for header in headers {
    print("\(header.field): \(header.value)")
}
```

---

### `Header`

A single header field.

```swift
public struct Header: Sendable, Equatable
```

| Property | Type | Description |
|----------|------|-------------|
| `id` | `HeaderId?` | Known header ID, if recognized |
| `field` | `String` | Raw field name (original casing) |
| `value` | `String` | Decoded text value |
| `rawValue` | `Data` | Raw bytes |

---

### `HeaderId`

Enum of well-known header fields: `subject`, `from`, `to`, `cc`, `bcc`, `replyTo`, `sender`, `date`, `messageId`, `inReplyTo`, `references`, `contentType`, `contentTransferEncoding`, `contentDisposition`, `contentId`, `mimeVersion`, `returnPath`, `received`, `dkimSignature`, `listUnsubscribe`, `listId`.

---

### `ContentType`

Parsed `Content-Type` header (RFC 2045).

```swift
public struct ContentType: Sendable, Equatable
```

| Property | Type | Description |
|----------|------|-------------|
| `mediaType` | `String` | e.g. `"text"`, `"multipart"` |
| `mediaSubtype` | `String` | e.g. `"plain"`, `"mixed"` |
| `mimeType` | `String` | e.g. `"text/plain"` |
| `charset` | `String?` | Charset parameter |
| `boundary` | `String?` | Boundary parameter |
| `name` | `String?` | Name parameter |
| `parameters` | `ParameterList` | All parameters |
| `isMultipart` | `Bool` | `multipart/*` |
| `isMessage` | `Bool` | `message/rfc822` |
| `isText` | `Bool` | `text/*` |
| `isSigned` | `Bool` | `multipart/signed` |
| `isEncrypted` | `Bool` | `multipart/encrypted` |
| `isSMime` | `Bool` | S/MIME entity |
| `isPGPEncrypted` | `Bool` | PGP encrypted entity |

```swift
let ct = ContentType.parse("text/html; charset=\"utf-8\"")
print(ct.mimeType)  // "text/html"
print(ct.charset)   // "utf-8"
```

---

### `ContentDisposition`

Parsed `Content-Disposition` header (RFC 2183).

```swift
public struct ContentDisposition: Sendable, Equatable
```

| Property | Type | Description |
|----------|------|-------------|
| `type` | `DispositionType` | `.inline`, `.attachment`, or `.other(String)` |
| `filename` | `String?` | Filename parameter |
| `size` | `Int?` | Size parameter |
| `parameters` | `ParameterList` | All parameters |

---

### `ContentEncoding`

Content-Transfer-Encoding values (RFC 2045).

```swift
public enum ContentEncoding: String, Sendable
```

Cases: `.sevenBit`, `.eightBit`, `.binary`, `.base64`, `.quotedPrintable`, `.uuEncode`.

---

### `ParserOptions`

Parser configuration.

```swift
public struct ParserOptions: Sendable
```

| Property | Type | Default | Description |
|----------|------|---------|-------------|
| `maxNestingDepth` | `Int` | `30` | Max multipart nesting |
| `maxPartCount` | `Int` | `300` | Max MIME parts |
| `maxHeaderLength` | `Int` | `65536` | Max single header size |
| `maxTotalHeaderSize` | `Int` | `1048576` | Max total headers size |
| `strict` | `Bool` | `false` | Strict RFC compliance |
| `defaultCharset` | `String` | `"utf-8"` | Fallback charset |

```swift
// Presets
ParserOptions.default  // lenient
ParserOptions.strict   // strict RFC compliance

// Custom
var opts = ParserOptions()
opts.maxPartCount = 50
opts.strict = true
let email = try EmailMessage(data: data, options: opts)
```

---

### `MimeParserError`

```swift
public enum MimeParserError: Error, Sendable
```

| Case | Description |
|------|-------------|
| `.emptyInput` | Empty data passed to parser |
| `.nestingDepthExceeded(Int)` | Multipart nesting too deep |
| `.partCountExceeded(Int)` | Too many MIME parts |
| `.headerTooLarge(Int)` | Single header exceeds limit |
| `.invalidHeader(String)` | Malformed header (strict mode) |

---

## Common Patterns

### Iterate all text parts

```swift
let mime = try EmailParser.parse(data: data)
if let multi = mime.body as? Multipart {
    for part in multi.allParts where part.contentType.isText {
        print(part.textContent ?? "")
    }
}
```

### Extract inline images for HTML rendering

```swift
let email = try EmailMessage(data: data)
for img in email.inlineAttachments {
    // Replace cid: references in HTML
    if let cid = img.contentId, let html = email.htmlBody {
        let dataURL = "data:\(img.mimeType);base64,\(img.data.base64EncodedString())"
        let fixedHTML = html.replacingOccurrences(of: "cid:\(cid)", with: dataURL)
    }
}
```

### Threading by References

```swift
let email = try EmailMessage(data: data)
let threadIds = email.references  // all referenced Message-IDs
let parent = email.inReplyTo      // direct parent Message-ID
```

### Handle embedded message/rfc822

```swift
func walk(_ entity: MimeEntity?) {
    guard let entity else { return }
    if let part = entity as? MimePart {
        print("Leaf: \(part.contentType.mimeType)")
    } else if let multi = entity as? Multipart {
        for child in multi.children { walk(child) }
    } else if let msg = entity as? MessagePart {
        print("Embedded message: \(msg.message.rawSubject ?? "")")
        walk(msg.message.body)
    }
}
walk(mime.body)
```

### Safe parsing with limits

```swift
var opts = ParserOptions()
opts.maxPartCount = 50
opts.maxNestingDepth = 10
do {
    let email = try EmailMessage(data: untrustedData, options: opts)
} catch let error as MimeParserError {
    switch error {
    case .partCountExceeded: print("Too complex")
    case .nestingDepthExceeded: print("Too nested")
    default: print("Parse error: \(error)")
    }
}
```
