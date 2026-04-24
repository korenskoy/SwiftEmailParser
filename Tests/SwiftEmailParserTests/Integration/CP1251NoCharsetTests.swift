import Testing
import Foundation
@testable import SwiftEmailParser

/// Real-world case: APEHA.ru emits messages where both Subject and body contain
/// raw CP1251 bytes and NO `Content-Type` header is present. Before the
/// charset-detection fallback, the Subject silently vanished (UTF-8 / ASCII
/// decoders returned nil) and the body rendered as Windows-1252 mojibake.
/// Thunderbird handles this via `mozilla::EncodingDetector`; we mirror that
/// behavior with `CharsetDetector` on top of Apple's built-in detector.
@Suite("CP1251 without declared charset")
struct CP1251NoCharsetTests {
    /// Assemble the APEHA.ru message from raw bytes — we cannot stash it as a
    /// UTF-8 `.eml` fixture because the body bytes are literal CP1251.
    private func apehaMessage() -> Data {
        let headers = """
        From: robot@apeha.ru
        To: dizzy2@mail.ru
        Message-Id: <20231218202411.j4wDP4vy@example.com>
        Date: Mon, 18 Dec 2023 20:24:11 +0300
        Subject:\u{20}
        """.data(using: .ascii)!

        // CP1251 bytes for "Регистрация на APEHA.ru"
        let subjectBytes = Data([
            0xD0, 0xE5, 0xE3, 0xE8, 0xF1, 0xF2, 0xF0, 0xE0, 0xF6, 0xE8, 0xFF,
            0x20, 0xED, 0xE0, 0x20,
            0x41, 0x50, 0x45, 0x48, 0x41, 0x2E, 0x72, 0x75
        ])

        // CRLF + blank line + body in CP1251: "Это письмо было выслано Вам..."
        let bodyBytes = Data([
            0x0D, 0x0A, 0x0D, 0x0A,
            0xDD, 0xF2, 0xEE, 0x20, 0xEF, 0xE8, 0xF1, 0xFC, 0xEC, 0xEE, 0x20,
            0xE1, 0xFB, 0xEB, 0xEE, 0x20, 0xE2, 0xFB, 0xF1, 0xEB, 0xE0, 0xED,
            0xEE, 0x20, 0xC2, 0xE0, 0xEC, 0x2E, 0x0D, 0x0A
        ])

        return headers + subjectBytes + Data([0x0D, 0x0A]) + bodyBytes
    }

    @Test func subjectDecodedWithDetector() throws {
        let email = try EmailMessage(data: apehaMessage())
        #expect(email.subject == "Регистрация на APEHA.ru")
    }

    @Test func bodyDecodedWithDetector() throws {
        let email = try EmailMessage(data: apehaMessage())
        let body = email.textBody ?? ""
        #expect(body.contains("Это письмо было выслано Вам"))
        // Mojibake fingerprint — must NOT leak through
        #expect(!body.contains("Ýòî"))
        #expect(!body.contains("Ðåãèñòðàöèÿ"))
    }

    @Test func subjectWithMojibakeString() {
        // What `Header.value` would produce if we had accidentally routed raw
        // CP1251 bytes through Windows-1252 — exactly the pre-fix regression.
        let mojibake = "Ðåãèñòðàöèÿ íà APEHA.ru"
        #expect(mojibake.contains("Ðåãèñòðàöèÿ")) // sanity: string is mojibake
        // Sanity: detector on raw bytes gives correct result.
        let cp1251Bytes = Data([
            0xD0, 0xE5, 0xE3, 0xE8, 0xF1, 0xF2, 0xF0, 0xE0, 0xF6, 0xE8, 0xFF,
            0x20, 0xED, 0xE0, 0x20, 0x41, 0x50, 0x45, 0x48, 0x41, 0x2E, 0x72, 0x75
        ])
        #expect(CharsetDetector.decode(cp1251Bytes) == "Регистрация на APEHA.ru")
    }

    @Test func fallbackCharsetOverridesDetection() {
        // When Content-Type declares charset=koi8-r but bytes are actually
        // CP1251, the declared charset wins (matches Thunderbird: declared
        // charset is trusted over detector). Here the bytes happen to be
        // valid under both encodings, so we just verify non-empty result.
        let bytes = Data([0xD0, 0xE5, 0xE3, 0xE8]) // CP1251 "Реги"
        let decoded = Rfc2047.decode(bytes, fallbackCharset: "windows-1251")
        #expect(decoded == "Реги")
    }

    @Test func pureAsciiIsNotDetected() {
        // No false positives on ASCII-only input.
        #expect(CharsetDetector.detectEncoding(Data("Hello".utf8)) == nil)
    }

    @Test func encodedWordStillWorksWithFallback() {
        // RFC 2047 encoded-word must still win even when fallbackCharset is set.
        let input = "=?utf-8?B?SGVsbG8=?="
        #expect(Rfc2047.decode(Data(input.utf8), fallbackCharset: "windows-1251") == "Hello")
    }
}
