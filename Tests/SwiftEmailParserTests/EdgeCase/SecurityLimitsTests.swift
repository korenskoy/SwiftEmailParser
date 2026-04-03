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
}
