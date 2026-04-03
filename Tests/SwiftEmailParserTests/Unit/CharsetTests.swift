import Testing
import Foundation
@testable import SwiftEmailParser

@Suite("Charset Utilities")
struct CharsetTests {
    @Test func utf8Mapping() {
        #expect(CharsetUtils.encoding(forCharset: "utf-8") == .utf8)
        #expect(CharsetUtils.encoding(forCharset: "UTF-8") == .utf8)
        #expect(CharsetUtils.encoding(forCharset: "utf8") == .utf8)
    }

    @Test func asciiMapping() {
        #expect(CharsetUtils.encoding(forCharset: "us-ascii") == .ascii)
        #expect(CharsetUtils.encoding(forCharset: "ASCII") == .ascii)
    }

    @Test func iso8859TreatedAsWindows1252() {
        // Per WHATWG: ISO-8859-1 should be treated as Windows-1252
        let enc = CharsetUtils.encoding(forCharset: "iso-8859-1")
        #expect(enc == .windowsCP1252)
    }

    @Test func windows1252Mapping() {
        let enc = CharsetUtils.encoding(forCharset: "windows-1252")
        #expect(enc == .windowsCP1252)
    }

    @Test func japaneseEncodings() {
        #expect(CharsetUtils.encoding(forCharset: "iso-2022-jp") == .iso2022JP)
        #expect(CharsetUtils.encoding(forCharset: "shift_jis") == .shiftJIS)
    }

    @Test func decoderFallback() {
        let data = Data([0x48, 0x65, 0x6C, 0x6C, 0x6F]) // "Hello"
        #expect(CharsetDecoder.decode(data, charset: nil) == "Hello")
        #expect(CharsetDecoder.decode(data, charset: "utf-8") == "Hello")
    }

    @Test func decoderWithWindows1252() {
        // 0x93 and 0x94 are "smart quotes" in Windows-1252 (undefined in ISO-8859-1)
        let data = Data([0x93, 0x48, 0x65, 0x6C, 0x6C, 0x6F, 0x94])
        let decoded = CharsetDecoder.decode(data, charset: "windows-1252")
        #expect(decoded.contains("Hello"))
        #expect(decoded.contains("\u{201C}")) // left double quotation mark
    }
}
