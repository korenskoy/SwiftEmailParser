import Foundation

/// Base64 encoder (RFC 4648).
public enum Base64Encoder {
    private static let alphabet: [UInt8] = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".utf8)

    /// Encode data to base64 with line wrapping at specified column (default 76, 0 = no wrapping).
    public static func encode(_ data: Data, lineLength: Int = 76) -> Data {
        var output = Data()
        output.reserveCapacity((data.count + 2) / 3 * 4 + (lineLength > 0 ? data.count / lineLength * 2 : 0))

        var linePos = 0
        var i = 0
        let count = data.count

        data.withUnsafeBytes { rawBuffer in
            guard let bytes = rawBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }

            while i + 2 < count {
                let b0 = bytes[i], b1 = bytes[i + 1], b2 = bytes[i + 2]
                output.append(alphabet[Int(b0 >> 2)])
                output.append(alphabet[Int((b0 & 0x03) << 4 | b1 >> 4)])
                output.append(alphabet[Int((b1 & 0x0F) << 2 | b2 >> 6)])
                output.append(alphabet[Int(b2 & 0x3F)])
                i += 3
                linePos += 4
                if lineLength > 0 && linePos >= lineLength {
                    output.append(0x0D) // CR
                    output.append(0x0A) // LF
                    linePos = 0
                }
            }

            // Handle remaining 1 or 2 bytes
            if i < count {
                let b0 = bytes[i]
                output.append(alphabet[Int(b0 >> 2)])
                if i + 1 < count {
                    let b1 = bytes[i + 1]
                    output.append(alphabet[Int((b0 & 0x03) << 4 | b1 >> 4)])
                    output.append(alphabet[Int((b1 & 0x0F) << 2)])
                } else {
                    output.append(alphabet[Int((b0 & 0x03) << 4)])
                    output.append(0x3D) // =
                }
                output.append(0x3D) // =
            }
        }
        return output
    }
}
