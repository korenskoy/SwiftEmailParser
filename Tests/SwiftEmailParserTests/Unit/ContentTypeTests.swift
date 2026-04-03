import Testing
@testable import SwiftEmailParser

@Suite("ContentType Parsing")
struct ContentTypeTests {
    @Test func parseSimpleTextPlain() {
        let ct = ContentType.parse("text/plain")
        #expect(ct.mediaType == "text")
        #expect(ct.mediaSubtype == "plain")
        #expect(ct.mimeType == "text/plain")
        #expect(ct.isText)
        #expect(!ct.isMultipart)
    }

    @Test func parseWithCharset() {
        let ct = ContentType.parse("text/html; charset=\"utf-8\"")
        #expect(ct.mediaType == "text")
        #expect(ct.mediaSubtype == "html")
        #expect(ct.charset == "utf-8")
    }

    @Test func parseMultipartWithBoundary() {
        let ct = ContentType.parse("multipart/mixed; boundary=\"----=_Part_123\"")
        #expect(ct.isMultipart)
        #expect(ct.mediaSubtype == "mixed")
        #expect(ct.boundary == "----=_Part_123")
    }

    @Test func parseMessageRfc822() {
        let ct = ContentType.parse("message/rfc822")
        #expect(ct.isMessage)
    }

    @Test func parseCaseInsensitive() {
        let ct = ContentType.parse("TEXT/HTML; CHARSET=UTF-8")
        #expect(ct.mediaType == "text")
        #expect(ct.mediaSubtype == "html")
        #expect(ct.charset == "UTF-8")
    }

    @Test func parseMultipleParameters() {
        let ct = ContentType.parse("application/octet-stream; name=\"file.zip\"; size=12345")
        #expect(ct.mediaType == "application")
        #expect(ct.name == "file.zip")
    }

    @Test func parseCryptoTypes() {
        #expect(ContentType.parse("multipart/signed; protocol=\"application/pgp-signature\"").isSigned)
        #expect(ContentType.parse("multipart/encrypted").isEncrypted)
        #expect(ContentType.parse("application/pkcs7-mime").isSMime)
        #expect(ContentType.parse("application/pgp-encrypted").isPGPEncrypted)
    }

    @Test func defaultContentType() {
        let ct = ContentType.default
        #expect(ct.mediaType == "text")
        #expect(ct.mediaSubtype == "plain")
    }
}
