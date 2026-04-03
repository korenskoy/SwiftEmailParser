import Foundation

/// Quoted-Printable encoder (RFC 2045 §6.7).
public enum QuotedPrintableEncoder {
    /// Encode data as quoted-printable with line wrapping at 76 characters.
    public static func encode(_ data: Data) -> Data {
        var output = Data()
        output.reserveCapacity(data.count * 2)

        var lineLen = 0
        let maxLine = 76

        for byte in data {
            if byte == 0x0D || byte == 0x0A {
                // Pass through line endings
                output.append(byte)
                lineLen = 0
                continue
            }

            let needsEncoding = byte < 0x20 && byte != 0x09 // control chars except TAB
                || byte == 0x3D  // =
                || byte > 0x7E   // non-ASCII

            if needsEncoding {
                // Check if we need a soft break (=XX takes 3 chars)
                if lineLen + 3 > maxLine {
                    output.append(0x3D) // =
                    output.append(0x0D) // CR
                    output.append(0x0A) // LF
                    lineLen = 0
                }
                output.append(0x3D) // =
                output.append(hexChar(byte >> 4))
                output.append(hexChar(byte & 0x0F))
                lineLen += 3
            } else {
                if lineLen + 1 > maxLine {
                    output.append(0x3D) // =
                    output.append(0x0D)
                    output.append(0x0A)
                    lineLen = 0
                }
                output.append(byte)
                lineLen += 1
            }
        }
        return output
    }

    private static func hexChar(_ nibble: UInt8) -> UInt8 {
        nibble < 10 ? 0x30 + nibble : 0x41 + nibble - 10
    }
}
