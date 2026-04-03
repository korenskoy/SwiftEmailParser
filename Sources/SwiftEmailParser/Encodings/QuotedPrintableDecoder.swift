import Foundation

/// Quoted-Printable decoder (RFC 2045 §6.7).
public enum QuotedPrintableDecoder {
    /// Decode quoted-printable encoded data.
    /// Handles soft line breaks (= at end of line), hex escapes (=XX),
    /// and tolerates lowercase hex and invalid sequences.
    public static func decode(_ data: Data) -> Data {
        var output = Data()
        output.reserveCapacity(data.count)

        data.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else { return }
            let bytes = baseAddress.assumingMemoryBound(to: UInt8.self)
            let count = rawBuffer.count
            var i = 0

            while i < count {
                let byte = bytes[i]

                if byte == 0x3D { // =
                    if i + 2 < count {
                        let hi = bytes[i + 1]
                        let lo = bytes[i + 2]

                        // Soft line break: =\r\n or =\n
                        if hi == ParseUtils.cr && lo == ParseUtils.lf {
                            i += 3
                            continue
                        }
                        if hi == ParseUtils.lf {
                            i += 2
                            continue
                        }

                        // Hex escape
                        if let hv = ParseUtils.hexValue(of: hi),
                           let lv = ParseUtils.hexValue(of: lo) {
                            output.append(hv << 4 | lv)
                            i += 3
                            continue
                        }
                    } else if i + 1 < count && bytes[i + 1] == ParseUtils.lf {
                        // Soft line break: =\n (no CR)
                        i += 2
                        continue
                    }
                    // Invalid escape — pass through literally
                    output.append(byte)
                    i += 1
                } else {
                    output.append(byte)
                    i += 1
                }
            }
        }
        return output
    }
}
