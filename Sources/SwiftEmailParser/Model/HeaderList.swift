import Foundation

/// An ordered collection of email headers.
public struct HeaderList: Sendable, Equatable, Sequence {
    private var headers: [Header] = []

    public init() {}
    public init(_ headers: [Header]) { self.headers = headers }

    /// Number of headers.
    public var count: Int { headers.count }
    public var isEmpty: Bool { headers.isEmpty }

    /// Access by index.
    public subscript(index: Int) -> Header { headers[index] }

    /// Get the first header matching a known ID.
    public subscript(id: HeaderId) -> Header? {
        headers.first(where: { $0.id == id })
    }

    /// Get the first header matching a field name (case-insensitive).
    public func first(named fieldName: String) -> Header? {
        let lower = fieldName.lowercased()
        return headers.first(where: { $0.fieldLower == lower })
    }

    /// Get all headers matching a field name (case-insensitive).
    public func all(named fieldName: String) -> [Header] {
        let lower = fieldName.lowercased()
        return headers.filter { $0.fieldLower == lower }
    }

    /// Get all headers matching a known ID.
    public func all(id: HeaderId) -> [Header] {
        headers.filter { $0.id == id }
    }

    /// Get the decoded text value of the first header matching a known ID.
    public func value(for id: HeaderId) -> String? {
        self[id]?.value
    }

    /// Append a header.
    public mutating func append(_ header: Header) {
        headers.append(header)
    }

    /// Remove all headers matching a known ID.
    public mutating func removeAll(id: HeaderId) {
        headers.removeAll(where: { $0.id == id })
    }

    public func makeIterator() -> IndexingIterator<[Header]> {
        headers.makeIterator()
    }
}
