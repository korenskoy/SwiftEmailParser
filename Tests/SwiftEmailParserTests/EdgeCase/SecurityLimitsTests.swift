import Testing
import Foundation
@testable import SwiftEmailParser

@Suite("Security Limits & Edge Cases")
struct SecurityLimitsTests {
    @Test func nestingDepthLimit() {
        // Build a deeply nested multipart message (40 levels > default 30)
        var raw = ""
        let depth = 40
        for i in 0..<depth {
            raw += "Content-Type: multipart/mixed; boundary=\"b\(i)\"\r\n\r\n--b\(i)\r\n"
        }
        raw += "Content-Type: text/plain\r\n\r\nDeep content\r\n"
        for i in stride(from: depth - 1, through: 0, by: -1) {
            raw += "--b\(i)--\r\n"
        }

        #expect(throws: MimeParserError.self) {
            try EmailParser.parse(data: Data(raw.utf8))
        }
    }

    @Test func nestingWithCustomLimit() throws {
        // 5 levels with limit of 10 — should succeed
        var raw = ""
        let depth = 5
        for i in 0..<depth {
            raw += "Content-Type: multipart/mixed; boundary=\"b\(i)\"\r\n\r\n--b\(i)\r\n"
        }
        raw += "Content-Type: text/plain\r\n\r\nContent\r\n"
        for i in stride(from: depth - 1, through: 0, by: -1) {
            raw += "--b\(i)--\r\n"
        }

        let options = ParserOptions(maxNestingDepth: 10)
        let msg = try EmailParser.parse(data: Data(raw.utf8), options: options)
        #expect(msg.body != nil)
    }

    @Test func emptyBody() throws {
        let raw = "Subject: Empty\r\nContent-Type: text/plain\r\n\r\n"
        let msg = try EmailParser.parse(data: Data(raw.utf8))
        #expect(msg.rawSubject?.trimmingCharacters(in: .whitespaces) == "Empty")
        if let part = msg.body as? MimePart {
            #expect(part.rawContent.isEmpty)
        }
    }

    @Test func headerFolding() throws {
        let raw = "Subject: This is a very long\r\n subject that has been\r\n\tfolded across lines\r\nContent-Type: text/plain\r\n\r\nBody"
        let msg = try EmailParser.parse(data: Data(raw.utf8))
        let subject = msg.rawSubject ?? ""
        #expect(subject.contains("very long"))
        #expect(subject.contains("folded across lines"))
    }

    @Test func missingClosingBoundary() throws {
        // Common with IMAP truncation — EOF acts as implicit closing boundary
        let raw = "Content-Type: multipart/mixed; boundary=\"b\"\r\n\r\n" +
            "--b\r\nContent-Type: text/plain\r\n\r\nPart 1\r\n" +
            "--b\r\nContent-Type: text/plain\r\n\r\nPart 2\r\n"
        // No --b-- at the end

        let msg = try EmailParser.parse(data: Data(raw.utf8))
        if let multipart = msg.body as? Multipart {
            #expect(multipart.children.count == 2)
        }
    }

    @Test func boundaryWithTrailingWhitespace() throws {
        // RFC 2046 §5.1.1: trailing whitespace after boundary is allowed
        let raw = "Content-Type: multipart/mixed; boundary=\"b\"\r\n\r\n" +
            "--b   \r\nContent-Type: text/plain\r\n\r\nContent\r\n" +
            "--b--  \r\n"

        let msg = try EmailParser.parse(data: Data(raw.utf8))
        if let multipart = msg.body as? Multipart {
            #expect(multipart.children.count == 1)
        }
    }

    @Test func noMimeVersion() throws {
        // Many emails lack MIME-Version — should still parse
        let raw = "From: user@example.com\r\nSubject: No MIME\r\n\r\nPlain text body"
        let msg = try EmailParser.parse(data: Data(raw.utf8))
        #expect(msg.mimeVersion == nil)
        #expect(msg.body != nil)
    }

    @Test func lonelyLFLineEndings() throws {
        // Some systems use LF only (no CR)
        let raw = "From: user@example.com\nSubject: LF only\nContent-Type: text/plain\n\nBody with LF"
        let msg = try EmailParser.parse(data: Data(raw.utf8))
        #expect(msg.rawSubject?.trimmingCharacters(in: .whitespaces) == "LF only")
        if let part = msg.body as? MimePart {
            #expect(part.textContent?.contains("Body with LF") == true)
        }
    }

    @Test func rawNonAsciiInHeaders() throws {
        // Some MUAs put raw UTF-8 in headers without RFC 2047 encoding
        let raw = "From: Иван <ivan@example.com>\r\nSubject: Привет\r\nContent-Type: text/plain\r\n\r\nBody"
        let msg = try EmailParser.parse(data: Data(raw.utf8))
        let subject = msg.rawSubject?.trimmingCharacters(in: .whitespaces) ?? ""
        #expect(subject == "Привет")
    }

    @Test func multipartWithNoBoundaryParameter() throws {
        // Missing boundary — parser should handle gracefully
        let raw = "Content-Type: multipart/mixed\r\n\r\nSome content without boundaries"
        let msg = try EmailParser.parse(data: Data(raw.utf8))
        // Should produce a Multipart with content treated as single child
        #expect(msg.body != nil)
    }

    @Test func base64WithExtraChars() throws {
        // Broken base64 with interspersed garbage
        let raw = "Content-Type: text/plain\r\nContent-Transfer-Encoding: base64\r\n\r\nSGVs!!!bG8g###V29y\r\nbGQ="
        let msg = try EmailParser.parse(data: Data(raw.utf8))
        if let part = msg.body as? MimePart {
            let decoded = String(data: part.content, encoding: .utf8) ?? ""
            #expect(decoded == "Hello World")
        }
    }

    // MARK: - Regression: hostile inputs that previously crashed the parser

    @Test func rfc2231ParameterTrailingPercent() {
        // Regression: a trailing bare "%" in an RFC 2231 value caused
        // `String.index(after: endIndex)` to trap. Must pass through literally.
        let cd = ContentDisposition.parse("attachment; filename*=utf-8''abc%")
        #expect(cd.filename == "abc%")
    }

    @Test func rfc2231ParameterBarePercent() {
        // Edge of the same bug: the value is a single "%".
        let cd = ContentDisposition.parse("attachment; filename*=utf-8''%")
        #expect(cd.filename == "%")
    }

    @Test func rfc2231ParameterTruncatedHexStillDecodes() {
        // "%41" decodes to "A"; a following lone "%" must not derail decoding.
        let cd = ContentDisposition.parse("attachment; filename*=utf-8''%41%")
        #expect(cd.filename == "A%")
    }

    @Test func contentTypeNameTrailingPercent() {
        // Same decoder path reached via Content-Type name* parameter.
        let ct = ContentType.parse("application/octet-stream; name*=utf-8''file%")
        #expect(ct.name == "file%")
    }

    @Test func addressGroupWithManyColonsDoesNotOverflow() {
        // Regression: nested parseGroup↔parseAddress recursion overflowed the
        // stack on a colon-heavy header. Reaching the assert proves no crash.
        let value = String(repeating: "a:", count: 200_000)
        let list = AddressParser.parse(value)
        #expect(list.count <= 1)
    }

    @Test func addressManyColonsViaEmailDoesNotOverflow() throws {
        let value = String(repeating: "x:", count: 200_000)
        let raw = "From: \(value)\r\nSubject: s\r\n\r\nbody"
        let msg = try EmailMessage(data: Data(raw.utf8))
        #expect(msg.from.count >= 0)
    }

    @Test func legitimateAddressGroupStillParses() {
        // Ensure the recursion fix didn't break normal group parsing.
        let list = AddressParser.parse("Team: alice@example.com, Bob <bob@example.com>;")
        let mailboxes = list.allMailboxes
        #expect(mailboxes.count == 2)
        #expect(mailboxes.contains { $0.address == "alice@example.com" })
        #expect(mailboxes.contains { $0.address == "bob@example.com" })
    }

    // MARK: - Header length limit (maxHeaderLength)

    @Test func oversizedHeaderTruncatedInLenientMode() throws {
        // A single 5000-byte Subject with maxHeaderLength=100: lenient parsing
        // must not throw and must cap the stored value rather than buffer it all.
        let huge = String(repeating: "a", count: 5000)
        let raw = "Subject: \(huge)\r\nContent-Type: text/plain\r\n\r\nbody"
        let options = ParserOptions(maxHeaderLength: 100)
        let msg = try EmailParser.parse(data: Data(raw.utf8), options: options)
        let subjectLen = msg.headers[.subject]?.rawValue.count ?? 0
        #expect(subjectLen <= 100)
        #expect(msg.body != nil)
    }

    @Test func oversizedHeaderThrowsInStrictMode() {
        let huge = String(repeating: "a", count: 5000)
        let raw = "Subject: \(huge)\r\nContent-Type: text/plain\r\n\r\nbody"
        let options = ParserOptions(maxHeaderLength: 100, strict: true)
        #expect(throws: MimeParserError.self) {
            try EmailParser.parse(data: Data(raw.utf8), options: options)
        }
    }

    // MARK: - Nested message/rfc822 depth limit

    @Test func nestedMessageRfc822RespectsDepthLimit() {
        // Each message/rfc822 wrapper now counts toward maxNestingDepth, so a
        // long forward-of-forward chain is rejected instead of recursing freely.
        var raw = ""
        for _ in 0..<8 {
            raw += "Content-Type: message/rfc822\r\n\r\n"
        }
        raw += "Content-Type: text/plain\r\n\r\ndeep"
        let options = ParserOptions(maxNestingDepth: 3)
        #expect(throws: MimeParserError.self) {
            try EmailParser.parse(data: Data(raw.utf8), options: options)
        }
    }

    @Test func shallowNestedMessageRfc822StillParses() throws {
        // A couple of forward levels must still parse under the default limit.
        let inner = "Content-Type: text/plain\r\n\r\nhello"
        let mid = "Content-Type: message/rfc822\r\n\r\n\(inner)"
        let raw = "Content-Type: message/rfc822\r\n\r\n\(mid)"
        let msg = try EmailParser.parse(data: Data(raw.utf8))
        #expect(msg.body != nil)
    }
}
