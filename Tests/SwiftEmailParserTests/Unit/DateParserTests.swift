import Testing
import Foundation
@testable import SwiftEmailParser

@Suite("RFC 2822 Date Parsing")
struct DateParserTests {
    @Test func parseStandardDate() {
        let date = DateParser.parse("Mon, 21 Nov 1997 09:55:06 -0600")
        #expect(date != nil)
        let calendar = Calendar(identifier: .gregorian)
        let components = calendar.dateComponents(in: TimeZone(secondsFromGMT: -6 * 3600)!, from: date!)
        #expect(components.year == 1997)
        #expect(components.month == 11)
        #expect(components.day == 21)
        #expect(components.hour == 9)
        #expect(components.minute == 55)
    }

    @Test func parseDateWithoutDayOfWeek() {
        let date = DateParser.parse("21 Nov 1997 09:55:06 -0600")
        #expect(date != nil)
    }

    @Test func parseDateWithNamedTimezone() {
        let date = DateParser.parse("Mon, 21 Nov 1997 09:55:06 GMT")
        #expect(date != nil)
    }

    @Test func parseTwoDigitYear() {
        // Year < 50 → 2000s
        let date1 = DateParser.parse("1 Jan 25 12:00:00 +0000")
        #expect(date1 != nil)
        let components1 = Calendar(identifier: .gregorian).dateComponents(
            in: TimeZone(secondsFromGMT: 0)!, from: date1!
        )
        #expect(components1.year == 2025)

        // Year >= 50 → 1900s
        let date2 = DateParser.parse("1 Jan 99 12:00:00 +0000")
        #expect(date2 != nil)
        let components2 = Calendar(identifier: .gregorian).dateComponents(
            in: TimeZone(secondsFromGMT: 0)!, from: date2!
        )
        #expect(components2.year == 1999)
    }

    @Test func parsePositiveTimezoneOffset() {
        let date = DateParser.parse("1 Jan 2024 12:00:00 +0530")
        #expect(date != nil)
    }

    @Test func parseEmptyString() {
        #expect(DateParser.parse("") == nil)
    }

    @Test func parseInvalidString() {
        #expect(DateParser.parse("not a date") == nil)
    }
}
