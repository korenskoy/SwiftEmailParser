import Testing
import Foundation
@testable import SwiftEmailParser

@Suite("EmailMessage High-Level API")
struct EmailMessageTests {
    static let fullEmail = """
        From: =?utf-8?B?0JjQstCw0L0=?= <ivan@example.com>\r
        To: Alice <alice@example.com>, Bob <bob@example.com>\r
        Cc: Charlie <charlie@example.com>\r
        Subject: =?utf-8?B?0J/RgNC40LLQtdGC?=\r
        Date: Mon, 21 Nov 2024 09:55:06 -0600\r
        Message-ID: <abc123@example.com>\r
        In-Reply-To: <prev@example.com>\r
        References: <first@example.com> <prev@example.com>\r
        MIME-Version: 1.0\r
        Content-Type: multipart/mixed; boundary="bound"\r
        \r
        --bound\r
        Content-Type: multipart/alternative; boundary="alt"\r
        \r
        --alt\r
        Content-Type: text/plain; charset=utf-8\r
        \r
        Привет, мир!\r
        --alt\r
        Content-Type: text/html; charset=utf-8\r
        \r
        <p>Привет, мир!</p>\r
        --alt--\r
        --bound\r
        Content-Type: application/pdf\r
        Content-Disposition: attachment; filename="report.pdf"\r
        Content-Transfer-Encoding: base64\r
        \r
        SGVsbG8=\r
        --bound--\r\n
        """

    @Test func subject() throws {
        let email = try EmailMessage(data: Data(Self.fullEmail.utf8))
        #expect(email.subject == "Привет")
    }

    @Test func from() throws {
        let email = try EmailMessage(data: Data(Self.fullEmail.utf8))
        #expect(email.from.count == 1)
        #expect(email.from[0].name == "Иван")
        #expect(email.from[0].address == "ivan@example.com")
    }

    @Test func to() throws {
        let email = try EmailMessage(data: Data(Self.fullEmail.utf8))
        #expect(email.to.count == 2)
        #expect(email.to[0].name == "Alice")
        #expect(email.to[1].address == "bob@example.com")
    }

    @Test func cc() throws {
        let email = try EmailMessage(data: Data(Self.fullEmail.utf8))
        #expect(email.cc.count == 1)
        #expect(email.cc[0].address == "charlie@example.com")
    }

    @Test func date() throws {
        let email = try EmailMessage(data: Data(Self.fullEmail.utf8))
        #expect(email.date != nil)
    }

    @Test func messageId() throws {
        let email = try EmailMessage(data: Data(Self.fullEmail.utf8))
        #expect(email.messageId == "abc123@example.com")
    }

    @Test func references() throws {
        let email = try EmailMessage(data: Data(Self.fullEmail.utf8))
        #expect(email.references.count == 2)
        #expect(email.references[0] == "first@example.com")
    }

    @Test func textBody() throws {
        let email = try EmailMessage(data: Data(Self.fullEmail.utf8))
        #expect(email.textBody?.contains("Привет, мир!") == true)
    }

    @Test func htmlBody() throws {
        let email = try EmailMessage(data: Data(Self.fullEmail.utf8))
        #expect(email.htmlBody?.contains("<p>Привет, мир!</p>") == true)
    }

    @Test func attachments() throws {
        let email = try EmailMessage(data: Data(Self.fullEmail.utf8))
        #expect(email.hasAttachments)
        #expect(email.attachments.count == 1)
        #expect(email.attachments[0].filename == "report.pdf")
        #expect(email.attachments[0].mimeType == "application/pdf")
        #expect(String(data: email.attachments[0].data, encoding: .utf8) == "Hello")
    }

    @Test func formattedAddress() {
        let addr = EmailAddress(name: "John Doe", address: "john@example.com")
        #expect(addr.formatted == "John Doe <john@example.com>")

        let bare = EmailAddress(address: "bare@example.com")
        #expect(bare.formatted == "bare@example.com")
    }

    @Test func customHeader() throws {
        let raw = "X-Custom: =?utf-8?B?0KLQtdGB0YI=?=\r\nContent-Type: text/plain\r\n\r\nBody"
        let email = try EmailMessage(data: Data(raw.utf8))
        #expect(email.header("X-Custom") == "Тест")
    }

    @Test func attachmentFilenameRfc2047Decoded() throws {
        let raw = """
            From: test@example.com\r
            Content-Type: multipart/mixed; boundary="bound"\r
            \r
            --bound\r
            Content-Type: text/plain\r
            \r
            Body\r
            --bound\r
            Content-Type: application/msword;\r
            \tname="=?windows-1251?B?yO3x8vDz6vbp?="\r
            Content-Disposition: attachment;\r
            \tfilename="=?windows-1251?B?yO3x8vDz6vbp?="\r
            Content-Transfer-Encoding: base64\r
            \r
            AAAA\r
            --bound--\r\n
            """
        let email = try EmailMessage(data: Data(raw.utf8))
        #expect(email.attachments.count == 1)
        let filename = email.attachments[0].filename
        #expect(filename != nil)
        #expect(filename?.hasPrefix("=?") != true, "Filename should be RFC 2047 decoded, not raw encoded-word")
        #expect(filename == "Инструкцй")
    }

    @Test func attachmentFilenameMultiLineRfc2047() throws {
        let raw = "From: test@example.com\r\n" +
            "Content-Type: multipart/mixed; boundary=\"bound\"\r\n" +
            "\r\n" +
            "--bound\r\n" +
            "Content-Type: text/plain\r\n" +
            "\r\n" +
            "Body\r\n" +
            "--bound\r\n" +
            "Content-Type: application/msword;\r\n" +
            "\tname=\"=?windows-1251?B?yO3x8vDz6vbo/yDv7iDv7uvz9+Xt6P4g7+4g5+Dq4OfgIPEg5O7x8uDi?=\r\n" +
            "\t=?windows-1251?B?6u7pIOIg8OXj6O7tLmRvYw==?=\"\r\n" +
            "Content-Disposition: attachment;\r\n" +
            "\tfilename=\"=?windows-1251?B?yO3x8vDz6vbo/yDv7iDv7uvz9+Xt6P4g7+4g5+Dq4OfgIPEg5O7x8uDi?=\r\n" +
            "\t=?windows-1251?B?6u7pIOIg8OXj6O7tLmRvYw==?=\"\r\n" +
            "Content-Transfer-Encoding: base64\r\n" +
            "\r\n" +
            "AAAA\r\n" +
            "--bound--\r\n"
        let email = try EmailMessage(data: Data(raw.utf8))
        #expect(email.attachments.count == 1)
        let filename = email.attachments[0].filename
        #expect(filename != nil)
        #expect(filename?.hasPrefix("=?") != true, "Filename must be RFC 2047 decoded")
        #expect(filename?.hasSuffix(".doc") == true, "Filename must end with .doc")
        // Full decoded: "Инструкция по получению по заказа с доставкой в регион.doc"
        #expect(filename?.contains("Инструкция") == true)
        #expect(filename?.contains("регион") == true)
    }

    @Test func inlineAttachmentWithoutDisposition() throws {
        let raw = """
            From: test@example.com\r
            Content-Type: multipart/related;\r
            \tboundary="outer"\r
            \r
            --outer\r
            Content-Type: multipart/alternative;\r
            \tboundary="inner"\r
            \r
            --inner\r
            Content-Type: text/plain; charset=utf-8\r
            Content-Transfer-Encoding: 8bit\r
            \r
            Plain text body\r
            --inner\r
            Content-Type: text/html; charset=utf-8\r
            Content-Transfer-Encoding: 8bit\r
            \r
            <html><body><img src="cid:logo">HTML body</body></html>\r
            --inner--\r
            --outer\r
            Content-Type: image/png; name="logo.png"\r
            Content-Transfer-Encoding: base64\r
            Content-ID: <logo>\r
            \r
            iVBORw0KGgo=\r
            --outer--\r\n
            """
        let email = try EmailMessage(data: Data(raw.utf8))

        #expect(email.textBody?.contains("Plain text body") == true)
        #expect(email.htmlBody?.contains("cid:logo") == true)

        #expect(email.inlineAttachments.count == 1)
        #expect(email.inlineAttachments[0].contentId == "logo")
        #expect(email.inlineAttachments[0].filename == "logo.png")
        #expect(email.inlineAttachments[0].mimeType == "image/png")
        #expect(email.inlineAttachments[0].isInline == true)
    }

    @Test func cryptoDetection() throws {
        let signed = "Content-Type: multipart/signed; boundary=\"sig\"; protocol=\"application/pgp-signature\"\r\n\r\n" +
            "--sig\r\nContent-Type: text/plain\r\n\r\nSigned content\r\n--sig\r\nContent-Type: application/pgp-signature\r\n\r\nsignature\r\n--sig--\r\n"
        let email = try EmailMessage(data: Data(signed.utf8))
        #expect(email.isSigned)
        #expect(!email.isEncrypted)
    }

    /// Thunderbird "Forward As Attachment" produces multipart/mixed with an
    /// empty text/plain user-comment followed by a message/rfc822 enclosure.
    /// The enclosure must surface as a chip-attachment (filename + raw RFC822
    /// bytes), not be silently swallowed into the outer body.
    @Test func forwardAsAttachmentSurfacedAsChip() throws {
        guard let url = Bundle.module.url(
            forResource: "thunderbird-forward-as-attachment",
            withExtension: "eml",
            subdirectory: "Resources/custom"
        ) else {
            Issue.record("Fixture missing")
            return
        }
        let data = try Data(contentsOf: url)
        let email = try EmailMessage(data: data)

        // Outer body is empty — the user-comment text/plain carries no content,
        // and the embedded message must NOT leak into the outer body.
        #expect((email.textBody ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(email.htmlBody == nil)

        // The message/rfc822 part is surfaced as exactly one non-inline chip,
        // named after Content-Disposition filename with .eml suffix appended.
        #expect(email.attachments.count == 1)
        let chip = try #require(email.attachments.first)
        #expect(chip.filename == "Re: Rambler.eml")
        #expect(chip.mimeType == "message/rfc822")
        #expect(chip.isInline == false)

        // Raw bytes must contain the inner Subject / From so a downstream
        // mail client can re-open the saved .eml file. Decode as ISO-8859-1
        // (1-byte-per-byte) since the body contains raw KOI8-R bytes.
        let raw = chip.data
        let asString = String(data: raw, encoding: .isoLatin1) ?? ""
        #expect(asString.contains("Subject: Re: Rambler"))
        #expect(asString.contains("From: Dmitry Pljonkin"))
        #expect(email.hasAttachments)
    }
}
