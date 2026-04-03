import Foundation

/// Low-level byte parsing utilities.
public enum ParseUtils {
    // MARK: - ASCII Constants

    static let cr: UInt8 = 0x0D
    static let lf: UInt8 = 0x0A
    static let space: UInt8 = 0x20
    static let tab: UInt8 = 0x09
    static let semicolon: UInt8 = 0x3B // ;
    static let equals: UInt8 = 0x3D    // =
    static let quote: UInt8 = 0x22     // "
    static let backslash: UInt8 = 0x5C // \.
    static let openParen: UInt8 = 0x28 // (
    static let closeParen: UInt8 = 0x29 // )
    static let openAngle: UInt8 = 0x3C // <
    static let closeAngle: UInt8 = 0x3E // >
    static let at: UInt8 = 0x40        // @
    static let comma: UInt8 = 0x2C     // ,
    static let colon: UInt8 = 0x3A     // :
    static let dot: UInt8 = 0x2E       // .
    static let dash: UInt8 = 0x2D      // -
    static let questionMark: UInt8 = 0x3F // ?

    // MARK: - Character Classification

    @inline(__always)
    static func isWhitespace(_ byte: UInt8) -> Bool {
        byte == space || byte == tab
    }

    @inline(__always)
    static func isDigit(_ byte: UInt8) -> Bool {
        byte >= 0x30 && byte <= 0x39 // 0-9
    }

    @inline(__always)
    static func isAlpha(_ byte: UInt8) -> Bool {
        (byte >= 0x41 && byte <= 0x5A) || (byte >= 0x61 && byte <= 0x7A)
    }

    @inline(__always)
    static func isTokenChar(_ byte: UInt8) -> Bool {
        // RFC 2045: token chars are any ASCII 33-126 except tspecials
        byte > 0x20 && byte < 0x7F && !isTSpecial(byte)
    }

    @inline(__always)
    static func isTSpecial(_ byte: UInt8) -> Bool {
        switch byte {
        case 0x28, 0x29, // ( )
             0x3C, 0x3E, // < >
             0x40,       // @
             0x2C,       // ,
             0x3B,       // ;
             0x3A,       // :
             0x5C,       // backslash
             0x22,       // "
             0x2F,       // /
             0x5B, 0x5D, // [ ]
             0x3F,       // ?
             0x3D:       // =
            return true
        default:
            return false
        }
    }

    // MARK: - Scanning

    /// Skip whitespace bytes, returning the new index.
    static func skipWhitespace(in bytes: UnsafeBufferPointer<UInt8>, from index: Int) -> Int {
        var i = index
        while i < bytes.count && isWhitespace(bytes[i]) {
            i += 1
        }
        return i
    }

    /// Skip folding whitespace (CRLF followed by WSP) and plain whitespace.
    static func skipFoldingWhitespace(in bytes: UnsafeBufferPointer<UInt8>, from index: Int) -> Int {
        var i = index
        while i < bytes.count {
            if isWhitespace(bytes[i]) {
                i += 1
            } else if i + 2 < bytes.count && bytes[i] == cr && bytes[i + 1] == lf && isWhitespace(bytes[i + 2]) {
                i += 3
            } else if i + 1 < bytes.count && bytes[i] == lf && isWhitespace(bytes[i + 1]) {
                i += 2
            } else {
                break
            }
        }
        return i
    }

    /// Skip an RFC 5322 comment (parenthesized, nested).
    /// Returns the index after the closing paren, or `from` if not a comment.
    static func skipComment(in bytes: UnsafeBufferPointer<UInt8>, from index: Int) -> Int {
        guard index < bytes.count && bytes[index] == openParen else { return index }
        var i = index + 1
        var depth = 1
        while i < bytes.count && depth > 0 {
            switch bytes[i] {
            case backslash:
                i += 2 // skip escaped char
            case openParen:
                depth += 1
                i += 1
            case closeParen:
                depth -= 1
                i += 1
            default:
                i += 1
            }
        }
        return i
    }

    /// Skip CFWS (comments and folding whitespace).
    static func skipCFWS(in bytes: UnsafeBufferPointer<UInt8>, from index: Int) -> Int {
        var i = skipFoldingWhitespace(in: bytes, from: index)
        while i < bytes.count && bytes[i] == openParen {
            i = skipComment(in: bytes, from: i)
            i = skipFoldingWhitespace(in: bytes, from: i)
        }
        return i
    }

    /// Read a token (RFC 2045) starting at `index`.
    /// Returns `(token, nextIndex)` or `nil` if no token at position.
    static func readToken(in bytes: UnsafeBufferPointer<UInt8>, from index: Int) -> (String, Int)? {
        var i = index
        while i < bytes.count && isTokenChar(bytes[i]) {
            i += 1
        }
        guard i > index else { return nil }
        let token = String(bytes: UnsafeBufferPointer(rebasing: bytes[index..<i]), encoding: .ascii) ?? ""
        return (token, i)
    }

    /// Read a quoted-string (RFC 5322) starting at `index`.
    /// Returns `(unescaped string, nextIndex)` or `nil` if not a quoted-string.
    static func readQuotedString(in bytes: UnsafeBufferPointer<UInt8>, from index: Int) -> (String, Int)? {
        guard index < bytes.count && bytes[index] == quote else { return nil }
        var i = index + 1
        var result: [UInt8] = []
        while i < bytes.count && bytes[i] != quote {
            if bytes[i] == backslash && i + 1 < bytes.count {
                i += 1
                result.append(bytes[i])
            } else {
                result.append(bytes[i])
            }
            i += 1
        }
        if i < bytes.count { i += 1 } // skip closing quote
        let str = String(bytes: result, encoding: .utf8) ?? String(bytes: result, encoding: .ascii) ?? ""
        return (str, i)
    }

    /// Read a token or quoted-string value.
    static func readTokenOrQuotedString(in bytes: UnsafeBufferPointer<UInt8>, from index: Int) -> (String, Int)? {
        if index < bytes.count && bytes[index] == quote {
            return readQuotedString(in: bytes, from: index)
        }
        return readToken(in: bytes, from: index)
    }

    // MARK: - Hex

    static func hexValue(of byte: UInt8) -> UInt8? {
        switch byte {
        case 0x30...0x39: return byte - 0x30       // 0-9
        case 0x41...0x46: return byte - 0x41 + 10  // A-F
        case 0x61...0x66: return byte - 0x61 + 10  // a-f
        default: return nil
        }
    }

    // MARK: - Line Finding

    /// Find the index of the next line ending (CR, LF, or CRLF).
    /// Returns `(lineEndIndex, nextLineStartIndex)` or `nil` if no line ending found.
    static func findLineEnding(in bytes: UnsafeBufferPointer<UInt8>, from index: Int) -> (Int, Int)? {
        var i = index
        while i < bytes.count {
            if bytes[i] == cr {
                if i + 1 < bytes.count && bytes[i + 1] == lf {
                    return (i, i + 2)
                }
                return (i, i + 1)
            } else if bytes[i] == lf {
                return (i, i + 1)
            }
            i += 1
        }
        return nil
    }
}
