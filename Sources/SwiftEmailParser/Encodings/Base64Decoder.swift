import Foundation

/// Incremental Base64 decoder (RFC 4648) with tolerance for whitespace and missing padding.
public enum Base64Decoder {
    private static let decodeTable: [UInt8] = {
        var table = [UInt8](repeating: 0xFF, count: 256)
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".utf8)
        for (i, byte) in alphabet.enumerated() {
            table[Int(byte)] = UInt8(i)
        }
        return table
    }()

    /// Decode base64-encoded data. Tolerant of whitespace, line breaks, and missing padding.
    public static func decode(_ data: Data) -> Data {
        var output = Data()
        output.reserveCapacity(data.count * 3 / 4)

        var accumulator: UInt32 = 0
        var bitsCollected = 0

        for byte in data {
            let value = decodeTable[Int(byte)]
            guard value != 0xFF else {
                // Skip whitespace, line breaks, padding (=), and invalid chars
                continue
            }
            accumulator = (accumulator << 6) | UInt32(value)
            bitsCollected += 6

            if bitsCollected >= 8 {
                bitsCollected -= 8
                output.append(UInt8((accumulator >> bitsCollected) & 0xFF))
            }
        }
        return output
    }
}
