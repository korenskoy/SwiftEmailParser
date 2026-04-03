import Foundation

/// Utility for mapping MIME charset names to Swift String.Encoding values.
public enum CharsetUtils {
    /// Map a MIME charset name to a `String.Encoding`.
    /// Handles common aliases and the Windows-1252/ISO-8859-1 confusion.
    public static func encoding(forCharset charset: String) -> String.Encoding {
        let lower = charset.lowercased().trimmingCharacters(in: .whitespaces)

        switch lower {
        // UTF family
        case "utf-8", "utf8":
            return .utf8
        case "utf-16", "utf16":
            return .utf16
        case "utf-16be", "utf16be":
            return .utf16BigEndian
        case "utf-16le", "utf16le":
            return .utf16LittleEndian
        case "utf-32", "utf32":
            return .utf32
        case "utf-32be":
            return .utf32BigEndian
        case "utf-32le":
            return .utf32LittleEndian

        // ASCII
        case "us-ascii", "ascii", "us_ascii", "ansi_x3.4-1968", "iso-ir-6":
            return .ascii

        // ISO-8859-1 / Windows-1252 — per WHATWG, treat ISO-8859-1 as Windows-1252
        case "iso-8859-1", "iso_8859-1", "latin1", "l1", "iso8859-1", "iso88591",
             "windows-1252", "cp1252", "x-cp1252":
            return .windowsCP1252

        // Other ISO-8859 variants
        case "iso-8859-2", "iso_8859-2", "latin2", "l2":
            return .isoLatin2
        case "iso-8859-15", "iso_8859-15", "latin9":
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.isoLatin9.rawValue)))

        // Cyrillic
        case "windows-1251", "cp1251":
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.windowsCyrillic.rawValue)))
        case "koi8-r", "koi8r":
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.KOI8_R.rawValue)))
        case "koi8-u", "koi8u":
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.KOI8_U.rawValue)))
        case "iso-8859-5", "iso_8859-5":
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.isoLatinCyrillic.rawValue)))

        // Japanese
        case "iso-2022-jp", "iso2022jp":
            return .iso2022JP
        case "shift_jis", "shift-jis", "sjis", "x-sjis":
            return .shiftJIS
        case "euc-jp", "eucjp":
            return .japaneseEUC

        // Chinese
        case "gb2312", "gb_2312", "gbk", "gb18030", "x-gbk":
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
        case "big5", "big-5", "x-big5":
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.big5.rawValue)))

        // Korean
        case "euc-kr", "euckr", "ks_c_5601-1987":
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.EUC_KR.rawValue)))

        // Windows code pages
        case "windows-1250", "cp1250":
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.windowsLatin2.rawValue)))
        case "windows-1253", "cp1253":
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.windowsGreek.rawValue)))
        case "windows-1254", "cp1254":
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.windowsLatin5.rawValue)))
        case "windows-1255", "cp1255":
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.windowsHebrew.rawValue)))
        case "windows-1256", "cp1256":
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.windowsArabic.rawValue)))
        case "windows-1257", "cp1257":
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.windowsBalticRim.rawValue)))
        case "windows-1258", "cp1258":
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.windowsVietnamese.rawValue)))

        // Mac encodings
        case "macintosh", "mac", "x-mac-roman":
            return .macOSRoman

        default:
            // Try CFStringEncoding lookup as last resort
            let cfEncoding = CFStringConvertIANACharSetNameToEncoding(lower as CFString)
            if cfEncoding != kCFStringEncodingInvalidId {
                return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cfEncoding))
            }
            return .utf8
        }
    }
}
