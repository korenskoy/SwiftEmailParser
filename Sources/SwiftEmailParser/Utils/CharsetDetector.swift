import Foundation

/// Best-effort charset detection for 8-bit header/body bytes that arrive without
/// a declared charset (common for legacy Russian mailers like APEHA.ru which
/// drop Content-Type entirely and emit raw CP1251).
///
/// Wraps `NSString.stringEncoding(for:encodingOptions:convertedString:usedLossyConversion:)`
/// with a Cyrillic-aware suggested list. This mirrors what Thunderbird does via
/// `mozilla::EncodingDetector` (`mailnews/mime/src/comi18n.cpp:MIME_detect_charset`).
public enum CharsetDetector {
    /// Sample size cap — Apple's detector is O(n) and 4K is enough to
    /// disambiguate CP1251 vs CP1252 vs UTF-8 reliably.
    private static let sampleSize = 4096

    /// Detect the most likely encoding of the given bytes.
    /// Returns nil if all bytes are 7-bit ASCII (no detection needed) or the
    /// detector could not reach a non-lossy verdict.
    public static func detectEncoding(_ data: Data) -> String.Encoding? {
        guard !data.isEmpty else { return nil }
        // Pure ASCII: no detection needed.
        if data.allSatisfy({ $0 < 0x80 }) { return nil }

        let sample: Data = data.count > sampleSize ? data.prefix(sampleSize) : data
        var converted: NSString?
        var lossy: ObjCBool = false
        let rawEncoding = NSString.stringEncoding(
            for: Data(sample),
            encodingOptions: [
                .suggestedEncodingsKey: suggestedEncodings,
                .allowLossyKey: false,
            ],
            convertedString: &converted,
            usedLossyConversion: &lossy
        )
        if rawEncoding != 0 && !lossy.boolValue {
            return String.Encoding(rawValue: rawEncoding)
        }
        return nil
    }

    /// Try to decode `data` with a detected encoding. Returns nil on failure.
    public static func decode(_ data: Data) -> String? {
        guard let enc = detectEncoding(data) else { return nil }
        return String(data: data, encoding: enc)
    }

    // MARK: - Private

    /// Suggested encodings list. Order matters: detector prefers earlier ones
    /// when multiple fit. UTF-8 is first so valid UTF-8 wins over look-alike
    /// Latin-1. Cyrillic (CP1251/KOI8-R) before Western (CP1252) because the
    /// latter is the "accept anything" fallback and would mis-decode Cyrillic
    /// as mojibake.
    private static let suggestedEncodings: [UInt] = [
        String.Encoding.utf8.rawValue,
        cyrillicEncoding(.windowsCyrillic),
        cyrillicEncoding(.KOI8_R),
        String.Encoding.shiftJIS.rawValue,
        String.Encoding.japaneseEUC.rawValue,
        String.Encoding.windowsCP1252.rawValue,
        String.Encoding.isoLatin1.rawValue,
    ]

    private static func cyrillicEncoding(_ cf: CFStringEncodings) -> UInt {
        String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(cf.rawValue))).rawValue
    }
}
