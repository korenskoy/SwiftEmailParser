import Foundation

/// Decodes raw bytes to a String using a specified MIME charset name.
public enum CharsetDecoder {
    /// Decode bytes using the given charset name.
    /// Falls back to UTF-8, then ISO Latin 1 if the charset fails.
    public static func decode(_ data: Data, charset: String?) -> String {
        if let charset, !charset.isEmpty {
            let encoding = CharsetUtils.encoding(forCharset: charset)
            if let result = String(data: data, encoding: encoding) {
                return result
            }
        }
        // Fallback chain: UTF-8 → Windows-1252 → ISO Latin 1 (lossless for all byte values)
        return String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .windowsCP1252)
            ?? String(data: data, encoding: .isoLatin1)
            ?? ""
    }

    /// Decode a byte buffer using the given charset name.
    public static func decode(_ bytes: [UInt8], charset: String?) -> String {
        decode(Data(bytes), charset: charset)
    }
}
