import Testing
import Foundation
@testable import SwiftEmailParser

@Suite("Simple Message Parsing")
struct SimpleMessageTests {
    @Test func parseSimplePlainText() throws {
        let raw = """
        From: sender@example.com\r
        To: recipient@example.com\r
        Subject: Hello\r
        Date: Mon, 21 Nov 2024 09:55:06 -0600\r
        MIME-Version: 1.0\r
        Content-Type: text/plain; charset="utf-8"\r
        \r
        Hello, World!
        """
        let message = try EmailParser.parse(data: Data(raw.utf8))
        #expect(message.rawSubject?.trimmingCharacters(in: .whitespaces) == "Hello")
        #expect(message.rawFrom?.contains("sender@example.com") == true)
        #expect(message.rawTo?.contains("recipient@example.com") == true)
        #expect(message.mimeVersion?.trimmingCharacters(in: .whitespaces) == "1.0")

        if let part = message.body as? MimePart {
            #expect(part.contentType.mimeType == "text/plain")
            #expect(part.textContent?.contains("Hello, World!") == true)
        } else {
            #expect(Bool(false), "Expected MimePart body")
        }
    }

    @Test func parseMultipartMixed() throws {
        let raw = "MIME-Version: 1.0\r\n" +
            "Content-Type: multipart/mixed; boundary=\"boundary123\"\r\n" +
            "Subject: Test\r\n" +
            "\r\n" +
            "--boundary123\r\n" +
            "Content-Type: text/plain; charset=utf-8\r\n" +
            "\r\n" +
            "Hello body\r\n" +
            "--boundary123\r\n" +
            "Content-Type: application/octet-stream\r\n" +
            "Content-Disposition: attachment; filename=\"test.bin\"\r\n" +
            "Content-Transfer-Encoding: base64\r\n" +
            "\r\n" +
            "SGVsbG8=\r\n" +
            "--boundary123--\r\n"

        let message = try EmailParser.parse(data: Data(raw.utf8))

        guard let multipart = message.body as? Multipart else {
            #expect(Bool(false), "Expected Multipart body")
            return
        }

        #expect(multipart.children.count == 2)
        #expect(multipart.isMixed)

        // First child: text
        if let textPart = multipart.children[0] as? MimePart {
            #expect(textPart.contentType.mimeType == "text/plain")
            #expect(textPart.textContent?.contains("Hello body") == true)
        }

        // Second child: attachment
        if let attachment = multipart.children[1] as? MimePart {
            #expect(attachment.contentType.mimeType == "application/octet-stream")
            #expect(attachment.filename == "test.bin")
            #expect(attachment.isAttachment)
            let decoded = String(data: attachment.content, encoding: .utf8)
            #expect(decoded == "Hello")
        }
    }

    @Test func parseMultipartAlternative() throws {
        let raw = "Content-Type: multipart/alternative; boundary=\"alt-bound\"\r\n" +
            "\r\n" +
            "--alt-bound\r\n" +
            "Content-Type: text/plain\r\n" +
            "\r\n" +
            "Plain text\r\n" +
            "--alt-bound\r\n" +
            "Content-Type: text/html\r\n" +
            "\r\n" +
            "<p>HTML text</p>\r\n" +
            "--alt-bound--\r\n"

        let message = try EmailParser.parse(data: Data(raw.utf8))
        guard let multipart = message.body as? Multipart else {
            #expect(Bool(false), "Expected Multipart")
            return
        }

        #expect(multipart.isAlternative)
        #expect(multipart.children.count == 2)

        if let plain = multipart.children[0] as? MimePart {
            #expect(plain.contentType.mimeType == "text/plain")
        }
        if let html = multipart.children[1] as? MimePart {
            #expect(html.contentType.mimeType == "text/html")
        }
    }

    @Test func parseNestedMessage() throws {
        let raw = "Content-Type: multipart/mixed; boundary=\"outer\"\r\n" +
            "\r\n" +
            "--outer\r\n" +
            "Content-Type: text/plain\r\n" +
            "\r\n" +
            "Cover letter\r\n" +
            "--outer\r\n" +
            "Content-Type: message/rfc822\r\n" +
            "\r\n" +
            "From: inner@example.com\r\n" +
            "Subject: Inner message\r\n" +
            "Content-Type: text/plain\r\n" +
            "\r\n" +
            "Inner body\r\n" +
            "--outer--\r\n"

        let message = try EmailParser.parse(data: Data(raw.utf8))
        guard let multipart = message.body as? Multipart else {
            #expect(Bool(false), "Expected Multipart")
            return
        }

        #expect(multipart.children.count == 2)

        if let msgPart = multipart.children[1] as? MessagePart {
            #expect(msgPart.message.rawSubject?.trimmingCharacters(in: .whitespaces) == "Inner message")
            if let innerBody = msgPart.message.body as? MimePart {
                #expect(innerBody.textContent?.contains("Inner body") == true)
            }
        } else {
            #expect(Bool(false), "Expected MessagePart")
        }
    }

    @Test func parseQuotedPrintableBody() throws {
        let raw = "Content-Type: text/plain; charset=utf-8\r\n" +
            "Content-Transfer-Encoding: quoted-printable\r\n" +
            "\r\n" +
            "Hello =C3=BC World\r\n"

        let message = try EmailParser.parse(data: Data(raw.utf8))
        if let part = message.body as? MimePart {
            #expect(part.textContent == "Hello ü World\r\n")
        }
    }

    @Test func parseEmptyInput() {
        #expect(throws: MimeParserError.self) {
            try EmailParser.parse(data: Data())
        }
    }
}
