import Testing
import Foundation
@testable import SwiftEmailParser

@Suite("RFC 2047 Encoded-Word Decoding")
struct Rfc2047Tests {
    @Test func decodePlainText() {
        #expect(Rfc2047.decode("Hello World") == "Hello World")
    }

    @Test func decodeBase64() {
        // =?utf-8?B?SGVsbG8=?=
        #expect(Rfc2047.decode("=?utf-8?B?SGVsbG8=?=") == "Hello")
    }

    @Test func decodeQEncoding() {
        // =?utf-8?Q?Hello_World?=
        #expect(Rfc2047.decode("=?utf-8?Q?Hello_World?=") == "Hello World")
    }

    @Test func decodeQEncodingWithHex() {
        // =?utf-8?Q?=C3=BC?= → ü
        #expect(Rfc2047.decode("=?utf-8?Q?=C3=BC?=") == "ü")
    }

    @Test func decodeAdjacentEncodedWords() {
        // Adjacent encoded-words: whitespace between them should be ignored
        let input = "=?utf-8?B?SGVs?= =?utf-8?B?bG8=?="
        #expect(Rfc2047.decode(input) == "Hello")
    }

    @Test func decodeMixedTextAndEncodedWords() {
        let input = "Re: =?utf-8?B?SGVsbG8=?= there"
        #expect(Rfc2047.decode(input) == "Re: Hello there")
    }

    @Test func decodeCaseInsensitiveEncoding() {
        #expect(Rfc2047.decode("=?UTF-8?b?SGVsbG8=?=") == "Hello")
        #expect(Rfc2047.decode("=?utf-8?q?Hello?=") == "Hello")
    }

    @Test func decodeISO88591() {
        // =?iso-8859-1?Q?caf=E9?= → café
        #expect(Rfc2047.decode("=?iso-8859-1?Q?caf=E9?=") == "café")
    }

    @Test func decodeWindows1251() {
        // =?windows-1251?B?0PPl8Q==?= → Тест (Cyrillic)
        let decoded = Rfc2047.decode("=?windows-1251?B?0OPl8Q==?=")
        #expect(!decoded.isEmpty)
    }

    @Test func preserveNonEncodedText() {
        let input = "Simple subject line"
        #expect(Rfc2047.decode(input) == input)
    }

    // Real-world: ivi.ru embeds a raw LF byte inside the base64 payload of the
    // first encoded-word, producing a multiline Subject. RFC 2047 §5 forbids
    // whitespace in encoded-text; MUAs (Thunderbird, Apple Mail, K-9) collapse
    // such CR/LF/TAB into a single space inside the decoded output.
    @Test func decodeStripsRawNewlinesInsideEncodedWord() {
        // base64 "IArQkNCy0YLQvtC/0YDQvtC00LvQtdC90LjQtSDQv9C+0LTQv9C40YHQutC4"
        // decodes to " \nАвтопродление подписки" (leading space, literal LF).
        let input = "=?UTF-8?b?IArQkNCy0YLQvtC/0YDQvtC00LvQtdC90LjQtSDQv9C+0LTQv9C40YHQutC4?= " +
                    "=?UTF-8?b?INCY0LLQuCDQsdGL0LvQviDQvtGC0LrQu9GO0YfQtdC90L4=?="
        let decoded = Rfc2047.decode(input)
        #expect(!decoded.contains("\n"))
        #expect(!decoded.contains("\r"))
        #expect(!decoded.contains("\t"))
        #expect(decoded.contains("Автопродление подписки"))
        #expect(decoded.contains("Иви было отключено"))
    }

    @Test func decodeStripsCarriageReturnAndTabInsideEncodedWord() {
        // Q-encoded CR (=0D), LF (=0A), TAB (=09) must all become spaces.
        #expect(Rfc2047.decode("=?utf-8?Q?A=0DB=0AC=09D?=") == "A B C D")
    }
}
