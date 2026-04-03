import Foundation

/// RFC 2047 encoded-word decoder.
/// Handles `=?charset?B?base64?=` and `=?charset?Q?quoted-printable?=` sequences.
public enum Rfc2047 {
    /// Decode a header value that may contain RFC 2047 encoded-words.
    /// Adjacent encoded-words separated only by whitespace are concatenated
    /// (whitespace between them is ignored per RFC 2047 §6.2).
    public static func decode(_ value: String) -> String {
        decode(Data(value.utf8))
    }

    /// Decode from raw header value bytes.
    public static func decode(_ data: Data) -> String {
        data.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
                return String(data: data, encoding: .utf8) ?? ""
            }
            let bytes = UnsafeBufferPointer(start: base, count: rawBuffer.count)
            return decode(bytes)
        }
    }

    static func decode(_ bytes: UnsafeBufferPointer<UInt8>) -> String {
        let count = bytes.count
        guard count > 0 else { return "" }

        var result: [UInt8] = []
        result.reserveCapacity(count)
        var i = 0
        var lastWasEncodedWord = false

        while i < count {
            // Look for =? start
            if i + 1 < count && bytes[i] == 0x3D && bytes[i + 1] == 0x3F { // =?
                if let (decoded, afterEnd) = decodeEncodedWord(bytes, from: i) {
                    if lastWasEncodedWord {
                        // Adjacent encoded-words: skip whitespace between them (already consumed)
                    }
                    result.append(contentsOf: decoded)
                    i = afterEnd
                    lastWasEncodedWord = true
                    // Skip whitespace between adjacent encoded-words
                    let wsStart = i
                    var j = i
                    while j < count && (bytes[j] == 0x20 || bytes[j] == 0x09 || bytes[j] == 0x0D || bytes[j] == 0x0A) {
                        j += 1
                    }
                    // Check if next is another encoded-word
                    if j + 1 < count && bytes[j] == 0x3D && bytes[j + 1] == 0x3F {
                        i = j // skip the whitespace
                    } else {
                        // Not followed by encoded-word — keep the whitespace
                        lastWasEncodedWord = false
                        // whitespace not consumed, i stays
                    }
                    _ = wsStart // suppress unused warning
                    continue
                }
            }
            result.append(bytes[i])
            lastWasEncodedWord = false
            i += 1
        }

        return String(bytes: result, encoding: .utf8)
            ?? String(bytes: result, encoding: .windowsCP1252)
            ?? String(bytes: result, encoding: .isoLatin1)
            ?? ""
    }

    /// Attempt to decode a single encoded-word starting at `from`.
    /// Returns `(decodedBytes, indexAfterClosingEquals)` or nil.
    private static func decodeEncodedWord(
        _ bytes: UnsafeBufferPointer<UInt8>,
        from start: Int
    ) -> ([UInt8], Int)? {
        let count = bytes.count
        guard start + 4 < count, bytes[start] == 0x3D, bytes[start + 1] == 0x3F else { return nil }

        var i = start + 2

        // Read charset (until ?)
        let charsetStart = i
        while i < count && bytes[i] != 0x3F { i += 1 }
        guard i < count else { return nil }
        let charsetBytes = Array(bytes[charsetStart..<i])
        let charset = String(bytes: charsetBytes, encoding: .ascii) ?? "utf-8"
        i += 1 // skip ?

        // Read encoding (B or Q)
        guard i < count else { return nil }
        let encodingByte = bytes[i] | 0x20 // lowercase
        guard encodingByte == 0x62 || encodingByte == 0x71 else { return nil } // b or q
        i += 1

        // Skip ?
        guard i < count && bytes[i] == 0x3F else { return nil }
        i += 1

        // Read encoded text (until ?=)
        let textStart = i
        while i + 1 < count {
            if bytes[i] == 0x3F && bytes[i + 1] == 0x3D {
                break
            }
            i += 1
        }
        guard i + 1 < count else { return nil }
        let encodedData = Data(bytes[textStart..<i])
        i += 2 // skip ?=

        // Decode the payload
        let rawBytes: Data
        if encodingByte == 0x62 { // Base64
            rawBytes = Base64Decoder.decode(encodedData)
        } else { // Q encoding (like QP but _ = space)
            rawBytes = decodeQEncoding(encodedData)
        }

        // Convert from charset to UTF-8 bytes
        let encoding = CharsetUtils.encoding(forCharset: charset)
        if let str = String(data: rawBytes, encoding: encoding) {
            return (Array(str.utf8), i)
        }
        return (Array(rawBytes), i)
    }

    /// Decode Q-encoding (RFC 2047 §4.2): like quoted-printable but _ means space.
    private static func decodeQEncoding(_ data: Data) -> Data {
        var output = Data()
        output.reserveCapacity(data.count)

        var i = 0
        data.withUnsafeBytes { rawBuffer in
            guard let bytes = rawBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
            let count = rawBuffer.count

            while i < count {
                let byte = bytes[i]
                if byte == 0x5F { // _ → space
                    output.append(0x20)
                    i += 1
                } else if byte == 0x3D && i + 2 < count { // =XX
                    if let hv = ParseUtils.hexValue(of: bytes[i + 1]),
                       let lv = ParseUtils.hexValue(of: bytes[i + 2]) {
                        output.append(hv << 4 | lv)
                        i += 3
                    } else {
                        output.append(byte)
                        i += 1
                    }
                } else {
                    output.append(byte)
                    i += 1
                }
            }
        }
        return output
    }
}
