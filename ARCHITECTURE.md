# SwiftEmailParser — Architecture

A Swift 6 MIME/RFC 5322 parser structured in two layers: a low-level MIME tree builder and a
high-level email model. Inspired by MimeKit (C#, MIT), rewritten in Swift idioms.

---

## Source layout

```
Sources/SwiftEmailParser/
├── EmailParser.swift        # Public entry point
├── Model/                   # MIME tree types
├── Parser/                  # State-machine parser + options
├── HighLevel/               # EmailMessage, EmailAddress, Attachment
├── Encodings/               # Base64, QP, charset
├── Addressing/              # RFC 5322 address parser
└── Utils/
```

---

## Layer 1 — MIME model (`Model/`)

Byte-oriented types that map directly to RFC 2045/2046 structure.

| Type | Description |
|------|-------------|
| `MimeMessage` | Root of a parsed message; holds `HeaderList` + body |
| `MimeEntity` | Protocol adopted by all body parts |
| `MimePart` | Leaf part — `text/plain`, `image/png`, etc. |
| `Multipart` | Container for `multipart/*` with child entities |
| `MessagePart` | Embedded `message/rfc822` |
| `Header` | Name + raw bytes + decoded value |
| `HeaderList` | Ordered header collection |
| `ContentType` | Parsed `Content-Type` with parameters |
| `ContentDisposition` | Parsed `Content-Disposition` |
| `ContentEncoding` | Transfer-encoding enum |
| `ParameterList` | MIME parameters with RFC 2231 continuation support |

---

## Layer 2 — High-level model (`HighLevel/`)

Convenience wrappers over the MIME tree for common use cases.

| Type | Description |
|------|-------------|
| `EmailMessage` | Subject, from/to/cc/bcc, text/HTML body, attachments |
| `EmailAddress` | Display name + address string |
| `Attachment` | Filename, MIME type, decoded data, size |

---

## Parser (`Parser/`)

`MimeParser` is a single-pass, byte-oriented state machine (no string allocation in the hot
path). It reads `Data` directly, maintaining a boundary stack for nested `multipart/*`.

States: `headers → body → boundary → (recurse | complete)`

`ParserOptions` exposes configurable safety limits:

| Limit | Default |
|-------|---------|
| `maxNestingDepth` | 30 |
| `maxPartCount` | 300 |
| `maxHeaderLength` | 8 KB |
| `maxTotalHeaderSize` | 64 KB |

---

## Encodings (`Encodings/`)

| Module | RFC |
|--------|-----|
| `Base64Decoder` / `Base64Encoder` | RFC 2045 §6.8 — tolerant of missing padding and whitespace |
| `QuotedPrintableDecoder` / `QuotedPrintableEncoder` | RFC 2045 §6.7 |
| `CharsetDecoder` | Wraps `CFStringEncoding`; aliases table for common mis-labelled charsets |

RFC 2047 encoded-word decoding (`=?charset?B/Q?...?=`) is handled inside `MimeParser` during
header tokenisation.

---

## Addressing (`Addressing/`)

`AddressParser` implements RFC 5322 §3.4 with MimeKit-style error recovery: unquoted display
names, missing angle brackets, bare addresses. Returns `InternetAddress` /
`InternetAddressList`.

---

## Design decisions

**Bytes, not strings** — the parser never converts raw bytes to `String` until a charset is
known. This is critical for 8-bit legacy content and avoids silent data loss.

**No dependencies** — only `Foundation` (for `Data`, `CFStringEncoding`). The charset layer is
the sole platform tie; moving to ICU would unlock Linux/non-Apple targets.

**MimeKit inspiration** — type hierarchy (`MimeMessage → MimeEntity → MimePart / Multipart /
MessagePart`), boundary-stack algorithm, and RFC 2047 broken-input heuristics are adapted from
MimeKit (MIT). All code is original Swift.

**Swift 6 / `Sendable`** — all public types are `Sendable`. The parser is synchronous and
non-mutating after construction; no actor isolation is required by the library itself.
