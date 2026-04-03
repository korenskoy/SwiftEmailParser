import Foundation

/// A simple email address with optional display name.
public struct EmailAddress: Sendable, Equatable, Hashable {
    /// The display name (e.g., "John Doe").
    public let name: String?

    /// The email address (e.g., "john@example.com").
    public let address: String

    public init(name: String? = nil, address: String) {
        self.name = name
        self.address = address
    }

    /// Create from an InternetAddress (if it's a mailbox).
    init?(from internetAddress: InternetAddress) {
        switch internetAddress {
        case .mailbox(let name, let address):
            self.name = name
            self.address = address
        case .group:
            return nil
        }
    }

    /// Formatted display: "Name <address>" or just "address".
    public var formatted: String {
        if let name, !name.isEmpty {
            return "\(name) <\(address)>"
        }
        return address
    }
}
