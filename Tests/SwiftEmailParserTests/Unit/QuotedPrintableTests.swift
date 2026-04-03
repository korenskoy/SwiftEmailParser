import Testing
import Foundation
@testable import SwiftEmailParser

@Suite("Quoted-Printable Encoding/Decoding")
struct QuotedPrintableTests {
    @Test func decodeSimpleText() {
        let input = Data("Hello World".utf8)
        let decoded = QuotedPrintableDecoder.decode(input)
        #expect(String(data: decoded, encoding: .utf8) == "Hello World")
    }

    @Test func decodeHexEscapes() {
        let input = Data("=48=65=6C=6C=6F".utf8)
        let decoded = QuotedPrintableDecoder.decode(input)
        #expect(String(data: decoded, encoding: .utf8) == "Hello")
    }

    @Test func decodeLowercaseHex() {
        let input = Data("=c3=bc".utf8) // ü in UTF-8
        let decoded = QuotedPrintableDecoder.decode(input)
        #expect(String(data: decoded, encoding: .utf8) == "ü")
    }

    @Test func decodeSoftLineBreakCRLF() {
        let input = Data("soft=\r\nbreak".utf8)
        let decoded = QuotedPrintableDecoder.decode(input)
        #expect(String(data: decoded, encoding: .utf8) == "softbreak")
    }

    @Test func decodeSoftLineBreakLF() {
        let input = Data("soft=\nbreak".utf8)
        let decoded = QuotedPrintableDecoder.decode(input)
        #expect(String(data: decoded, encoding: .utf8) == "softbreak")
    }

    @Test func decodeInvalidEscape() {
        let input = Data("=ZZ".utf8)
        let decoded = QuotedPrintableDecoder.decode(input)
        #expect(String(data: decoded, encoding: .utf8) == "=ZZ")
    }

    @Test func encodeNonAscii() {
        let input = Data([0xC3, 0xBC]) // ü in UTF-8
        let encoded = QuotedPrintableEncoder.encode(input)
        #expect(String(data: encoded, encoding: .ascii) == "=C3=BC")
    }

    @Test func roundtrip() {
        let original = Data("Hello = World\r\nLine 2".utf8)
        let encoded = QuotedPrintableEncoder.encode(original)
        let decoded = QuotedPrintableDecoder.decode(encoded)
        #expect(decoded == original)
    }
}
