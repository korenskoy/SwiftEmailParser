import Foundation

/// RFC 2822 / RFC 5322 date parser.
/// Handles both standard and obsolete date formats commonly found in email.
public enum DateParser {
    private static let months: [String: Int] = [
        "jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6,
        "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12
    ]

    private static let timezones: [String: Int] = [
        "ut": 0, "utc": 0, "gmt": 0,
        "est": -5, "edt": -4,
        "cst": -6, "cdt": -5,
        "mst": -7, "mdt": -6,
        "pst": -8, "pdt": -7,
        // Military time zones
        "a": -1, "b": -2, "c": -3, "d": -4, "e": -5, "f": -6,
        "g": -7, "h": -8, "i": -9, "k": -10, "l": -11, "m": -12,
        "n": 1, "o": 2, "p": 3, "q": 4, "r": 5, "s": 6,
        "t": 7, "u": 8, "v": 9, "w": 10, "x": 11, "y": 12,
        "z": 0,
    ]

    /// Parse an RFC 2822 date string into a Date.
    /// Returns nil if the string cannot be parsed.
    public static func parse(_ value: String) -> Date? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Try ISO 8601 first (some modern systems use it)
        if let date = parseISO8601(trimmed) { return date }

        // Tokenize
        let tokens = tokenize(trimmed)
        guard tokens.count >= 4 else { return nil }

        var idx = 0

        // Skip optional day-of-week (e.g., "Mon,")
        if tokens[idx].allSatisfy(\.isLetter) {
            idx += 1
            if idx < tokens.count && tokens[idx] == "," { idx += 1 }
        }

        guard idx + 3 < tokens.count else { return nil }

        // Day
        guard let day = Int(tokens[idx]) else { return nil }
        idx += 1

        // Month
        guard let month = months[tokens[idx].lowercased()] else { return nil }
        idx += 1

        // Year
        guard var year = Int(tokens[idx]) else { return nil }
        idx += 1
        // Handle 2-digit years (RFC 2822 §4.3)
        if year < 50 { year += 2000 }
        else if year < 100 { year += 1900 }

        // Time (HH:MM or HH:MM:SS)
        var hour = 0, minute = 0, second = 0
        if idx < tokens.count {
            let timeParts = tokens[idx].split(separator: ":")
            if timeParts.count >= 2 {
                hour = Int(timeParts[0]) ?? 0
                minute = Int(timeParts[1]) ?? 0
                if timeParts.count >= 3 {
                    second = Int(timeParts[2]) ?? 0
                }
                idx += 1
            }
        }

        // Timezone
        var tzOffsetSeconds = 0
        if idx < tokens.count {
            let tz = tokens[idx]
            if let numericOffset = parseNumericTimezone(tz) {
                tzOffsetSeconds = numericOffset
            } else if let namedOffset = timezones[tz.lowercased()] {
                tzOffsetSeconds = namedOffset * 3600
            }
        }

        // Build DateComponents
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = second
        components.timeZone = TimeZone(secondsFromGMT: tzOffsetSeconds)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar.date(from: components)
    }

    private static func tokenize(_ string: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        for char in string {
            if char.isWhitespace || char == "," {
                if !current.isEmpty {
                    tokens.append(current)
                    current = ""
                }
            } else {
                current.append(char)
            }
        }
        if !current.isEmpty { tokens.append(current) }
        return tokens
    }

    private static func parseNumericTimezone(_ value: String) -> Int? {
        // +0530 or -0800
        guard value.count >= 4 else { return nil }
        let sign: Int
        var digits: String
        if value.hasPrefix("+") {
            sign = 1
            digits = String(value.dropFirst())
        } else if value.hasPrefix("-") {
            sign = -1
            digits = String(value.dropFirst())
        } else if value.allSatisfy(\.isNumber) && value.count == 4 {
            sign = 1
            digits = value
        } else {
            return nil
        }
        guard digits.count == 4, let hours = Int(digits.prefix(2)), let minutes = Int(digits.suffix(2)) else {
            return nil
        }
        return sign * (hours * 3600 + minutes * 60)
    }

    private static func parseISO8601(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: value)
    }
}
