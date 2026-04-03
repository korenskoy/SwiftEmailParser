import Testing
import Foundation
@testable import SwiftEmailParser

@Suite("Base64 Encoding/Decoding")
struct Base64Tests {
    @Test func decodeSimple() {
        let encoded = Data("SGVsbG8gV29ybGQ=".utf8)
        let decoded = Base64Decoder.decode(encoded)
        #expect(String(data: decoded, encoding: .utf8) == "Hello World")
    }

    @Test func decodeWithLineBreaks() {
        let encoded = Data("SGVs\r\nbG8g\nV29y\r\nbGQ=".utf8)
        let decoded = Base64Decoder.decode(encoded)
        #expect(String(data: decoded, encoding: .utf8) == "Hello World")
    }

    @Test func decodeWithoutPadding() {
        let encoded = Data("SGVsbG8".utf8) // Missing ==
        let decoded = Base64Decoder.decode(encoded)
        #expect(String(data: decoded, encoding: .utf8) == "Hello")
    }

    @Test func decodeEmpty() {
        #expect(Base64Decoder.decode(Data()).isEmpty)
    }

    @Test func encodeSimple() {
        let data = Data("Hello World".utf8)
        let encoded = Base64Encoder.encode(data, lineLength: 0)
        #expect(String(data: encoded, encoding: .ascii) == "SGVsbG8gV29ybGQ=")
    }

    @Test func roundtrip() {
        let original = Data("The quick brown fox jumps over the lazy dog.".utf8)
        let encoded = Base64Encoder.encode(original, lineLength: 0)
        let decoded = Base64Decoder.decode(encoded)
        #expect(decoded == original)
    }

    @Test func decodeWithSpaces() {
        let encoded = Data("SGVs bG8g V29y bGQ=".utf8)
        let decoded = Base64Decoder.decode(encoded)
        #expect(String(data: decoded, encoding: .utf8) == "Hello World")
    }
}
