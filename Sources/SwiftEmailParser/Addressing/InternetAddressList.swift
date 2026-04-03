import Foundation

/// An ordered list of Internet addresses parsed from a header value.
public struct InternetAddressList: Sendable, Equatable, Sequence {
    public let addresses: [InternetAddress]

    public init(_ addresses: [InternetAddress] = []) {
        self.addresses = addresses
    }

    public var count: Int { addresses.count }
    public var isEmpty: Bool { addresses.isEmpty }

    /// All mailbox addresses (flattening groups).
    public var allMailboxes: [(name: String?, address: String)] {
        addresses.flatMap(\.allMailboxes)
    }

    public func makeIterator() -> IndexingIterator<[InternetAddress]> {
        addresses.makeIterator()
    }
}
