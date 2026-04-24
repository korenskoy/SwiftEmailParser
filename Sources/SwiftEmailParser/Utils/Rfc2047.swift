import Foundation

/// RFC 2047 encoded-word decoder.
/// Handles `=?charset?B?base64?=` and `=?charset?Q?quoted-printable?=` sequences.
public enum Rfc2047 {
    /// Decode a header value that may contain RFC 2047 encoded-words.
    /// Adjacent encoded-words separated only by whitespace are concatenated
    /// (whitespace between them is ignored per RFC 2047 §6.2).
    public static func decode(_ value: String) -> String {
        decode(Data(value.utf8), fallbackCharset: nil)
    }

    /// Decode a header string with an explicit fallback charset for raw 8-bit
    /// bytes that are not wrapped in encoded-words (e.g. APEHA.ru subjects).
    public static func decode(_ value: String, fallbackCharset: String?) -> String {
        decode(Data(value.utf8), fallbackCharset: fallbackCharset)
    }

    /// Decode from raw header value bytes.
    public static func decode(_ data: Data) -> String {
        decode(data, fallbackCharset: nil)
    }

    /// Decode from raw header bytes, using `fallbackCharset` for any non-ASCII
    /// bytes that sit outside encoded-words. Mirrors Thunderbird's
    /// `convert8BitHeader(headerValue, fallbackCharset)` in jsmime.mjs.
    public static func decode(_ data: Data, fallbackCharset: String?) -> String {
        data.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
                return String(data: data, encoding: .utf8) ?? ""
            }
            let bytes = UnsafeBufferPointer(start: base, count: rawBuffer.count)
            return decode(bytes, fallbackCharset: fallbackCharset)
        }
    }

    static func decode(_ bytes: UnsafeBufferPointer<UInt8>) -> String {
        decode(bytes, fallbackCharset: nil)
    }

    static func decode(_ bytes: UnsafeBufferPointer<UInt8>, fallbackCharset: String?) -> String {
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

        return finalizeDecodedBytes(result, fallbackCharset: fallbackCharset)
    }

    /// Convert the collected byte buffer to a String using a best-effort chain:
    /// ASCII → UTF-8 → caller-supplied fallback charset → auto-detector → CP1252.
    /// Matches Thunderbird's `convert8BitHeader` behavior.
    private static func finalizeDecodedBytes(_ bytes: [UInt8], fallbackCharset: String?) -> String {
        if bytes.allSatisfy({ $0 < 0x80 }) {
            return String(bytes: bytes, encoding: .ascii) ?? ""
        }
        if let s = String(bytes: bytes, encoding: .utf8) { return s }
        if let cs = fallbackCharset, !cs.isEmpty {
            let enc = CharsetUtils.encoding(forCharset: cs)
            if enc != .utf8, let s = String(bytes: bytes, encoding: enc) { return s }
        }
        if let s = CharsetDetector.decode(Data(bytes)) { return s }
        return String(bytes: bytes, encoding: .windowsCP1252)
            ?? String(bytes: bytes, encoding: .isoLatin1)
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

        // Convert from charset to UTF-8 bytes.
        // RFC 2047 §5 forbids whitespace inside encoded-text; some senders still
        // embed raw CR/LF/TAB in the base64/Q payload (ivi.ru, some marketing blasts).
        // Headers are single-line after unfolding, so any CR/LF/TAB in the decoded
        // output is garbage — collapse to a single space, matching Thunderbird's
        // MimeHeaders_get_decoded_addr behavior.
        let encoding = CharsetUtils.encoding(forCharset: charset)
        if let str = String(data: rawBytes, encoding: encoding) {
            return (Array(sanitizeHeaderWhitespace(str).utf8), i)
        }
        return (sanitizeHeaderWhitespaceBytes(Array(rawBytes)), i)
    }

    /// Replace CR, LF, TAB inside a decoded encoded-word with a single space.
    /// Other control chars are left alone (some charsets emit C0 as legit text,
    /// e.g. \b in Windows-1252 aliases). See Thunderbird mimehdrs.cpp.
    private static func sanitizeHeaderWhitespace(_ s: String) -> String {
        guard s.contains(where: { $0 == "\r" || $0 == "\n" || $0 == "\t" }) else { return s }
        var out = String()
        out.reserveCapacity(s.count)
        for ch in s {
            if ch == "\r" || ch == "\n" || ch == "\t" {
                out.append(" ")
            } else {
                out.append(ch)
            }
        }
        return out
    }

    /// Byte-level fallback when charset decoding failed.
    private static func sanitizeHeaderWhitespaceBytes(_ b: [UInt8]) -> [UInt8] {
        var out = b
        for idx in out.indices {
            if out[idx] == 0x0D || out[idx] == 0x0A || out[idx] == 0x09 {
                out[idx] = 0x20
            }
        }
        return out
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
