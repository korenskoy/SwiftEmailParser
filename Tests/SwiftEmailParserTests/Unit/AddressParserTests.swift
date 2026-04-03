import Testing
import Foundation
@testable import SwiftEmailParser

@Suite("Address Parser")
struct AddressParserTests {
    @Test func parseSimpleAddress() {
        let list = AddressParser.parse("user@example.com")
        #expect(list.count == 1)
        #expect(list.addresses[0].address == "user@example.com")
        #expect(list.addresses[0].displayName == nil)
    }

    @Test func parseNameAndAddress() {
        let list = AddressParser.parse("John Doe <john@example.com>")
        #expect(list.count == 1)
        #expect(list.addresses[0].displayName == "John Doe")
        #expect(list.addresses[0].address == "john@example.com")
    }

    @Test func parseQuotedDisplayName() {
        let list = AddressParser.parse("\"Doe, John\" <john@example.com>")
        #expect(list.count == 1)
        #expect(list.addresses[0].displayName == "Doe, John")
        #expect(list.addresses[0].address == "john@example.com")
    }

    @Test func parseMultipleAddresses() {
        let list = AddressParser.parse("alice@example.com, Bob <bob@example.com>")
        #expect(list.count == 2)
        #expect(list.addresses[0].address == "alice@example.com")
        #expect(list.addresses[1].displayName == "Bob")
        #expect(list.addresses[1].address == "bob@example.com")
    }

    @Test func parseEncodedDisplayName() {
        let list = AddressParser.parse("=?utf-8?B?0JjQstCw0L0=?= <ivan@example.com>")
        #expect(list.count == 1)
        #expect(list.addresses[0].displayName == "Иван")
        #expect(list.addresses[0].address == "ivan@example.com")
    }

    @Test func parseEmptyString() {
        let list = AddressParser.parse("")
        #expect(list.isEmpty)
    }

    @Test func parseGroup() {
        let list = AddressParser.parse("Friends: alice@example.com, bob@example.com;")
        #expect(list.count == 1)
        if case .group(let name, let members) = list.addresses[0] {
            #expect(name == "Friends")
            #expect(members.count == 2)
        } else {
            #expect(Bool(false), "Expected group address")
        }
    }

    @Test func allMailboxes() {
        let list = AddressParser.parse("Alice <alice@a.com>, Bob <bob@b.com>")
        let mailboxes = list.allMailboxes
        #expect(mailboxes.count == 2)
        #expect(mailboxes[0].address == "alice@a.com")
        #expect(mailboxes[1].address == "bob@b.com")
    }
}
