import Foundation

/// A multipart MIME entity containing child entities separated by boundaries.
public final class Multipart: MimeEntity, @unchecked Sendable {
    /// The child entities.
    public let children: [MimeEntity]

    /// The multipart boundary string.
    public var boundary: String? { contentType.boundary }

    /// Text before the first boundary (usually ignored by mail clients).
    public let preamble: String?

    /// Text after the final boundary (usually ignored).
    public let epilogue: String?

    public init(
        headers: HeaderList,
        contentType: ContentType,
        contentDisposition: ContentDisposition? = nil,
        children: [MimeEntity] = [],
        preamble: String? = nil,
        epilogue: String? = nil
    ) {
        self.children = children
        self.preamble = preamble
        self.epilogue = epilogue
        super.init(headers: headers, contentType: contentType, contentDisposition: contentDisposition)
    }

    /// Whether this is multipart/alternative.
    public var isAlternative: Bool { contentType.mediaSubtype == "alternative" }

    /// Whether this is multipart/related.
    public var isRelated: Bool { contentType.mediaSubtype == "related" }

    /// Whether this is multipart/mixed.
    public var isMixed: Bool { contentType.mediaSubtype == "mixed" }

    /// Recursively find all leaf MimePart entities.
    public var allParts: [MimePart] {
        var result: [MimePart] = []
        collectParts(from: children, into: &result)
        return result
    }

    private func collectParts(from entities: [MimeEntity], into result: inout [MimePart]) {
        for entity in entities {
            if let part = entity as? MimePart {
                result.append(part)
            } else if let multi = entity as? Multipart {
                collectParts(from: multi.children, into: &result)
            } else if let msg = entity as? MessagePart {
                if let body = msg.message.body {
                    if let part = body as? MimePart {
                        result.append(part)
                    } else if let multi = body as? Multipart {
                        collectParts(from: multi.children, into: &result)
                    }
                }
            }
        }
    }
}
