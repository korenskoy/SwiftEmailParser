import Foundation

/// An email address — either a mailbox (name + address) or a group.
public enum InternetAddress: Sendable, Equatable {
    /// A single mailbox: optional display name + email address.
    case mailbox(name: String?, address: String)
    /// A group: display name + list of mailboxes.
    case group(name: String, members: [InternetAddress])

    /// The display name, if available.
    public var displayName: String? {
        switch self {
        case .mailbox(let name, _): return name
        case .group(let name, _): return name
        }
    }

    /// The email address (for mailbox) or nil (for group).
    public var address: String? {
        switch self {
        case .mailbox(_, let address): return address
        case .group: return nil
        }
    }

    /// All mailbox addresses (flattening groups).
    public var allMailboxes: [(name: String?, address: String)] {
        switch self {
        case .mailbox(let name, let address):
            return [(name: name, address: address)]
        case .group(_, let members):
            return members.flatMap(\.allMailboxes)
        }
    }
}
