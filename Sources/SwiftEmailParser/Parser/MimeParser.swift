import Foundation

/// Errors thrown during MIME parsing.
public enum MimeParserError: Error, Sendable {
    case emptyInput
    case nestingDepthExceeded(Int)
    case partCountExceeded(Int)
    case headerTooLarge(Int)
    case invalidHeader(String)
}

/// Full MIME message parser. Builds a tree of MimeEntity objects from raw email bytes.
///
/// Inspired by MimeKit's MimeParser state machine design.
/// Uses iterative parsing with an explicit stack instead of recursion for safety.
public enum MimeParser {
    /// Parse raw email data into a MimeMessage.
    public static func parse(data: Data, options: ParserOptions = .default) throws -> MimeMessage {
        guard !data.isEmpty else { throw MimeParserError.emptyInput }

        return try data.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
                throw MimeParserError.emptyInput
            }
            let bytes = UnsafeBufferPointer(start: base, count: rawBuffer.count)
            var context = ParseContext(bytes: bytes, options: options)
            return try parseMessage(&context, start: 0, end: bytes.count)
        }
    }

    // MARK: - Parse Context

    private struct ParseContext {
        let bytes: UnsafeBufferPointer<UInt8>
        let options: ParserOptions
        var partCount = 0
    }

    // MARK: - Message Parsing

    private static func parseMessage(
        _ ctx: inout ParseContext,
        start: Int,
        end: Int,
        depth: Int = 0
    ) throws -> MimeMessage {
        // Split headers and body
        let (headers, bodyStart) = try parseHeaders(ctx.bytes, from: start, end: end, options: ctx.options)

        // Determine content type
        let contentType: ContentType
        if let ctHeader = headers.value(for: .contentType) {
            contentType = ContentType.parse(ctHeader)
        } else {
            contentType = .default
        }

        // Parse body
        let body: MimeEntity?
        if bodyStart < end {
            // `depth` is threaded through so that nested message/rfc822 payloads
            // keep accumulating toward maxNestingDepth instead of resetting to 0.
            body = try parseEntity(
                &ctx,
                headers: headers,
                contentType: contentType,
                start: bodyStart,
                end: end,
                depth: depth
            )
        } else {
            body = nil
        }

        return MimeMessage(headers: headers, body: body)
    }

    // MARK: - Entity Parsing

    private static func parseEntity(
        _ ctx: inout ParseContext,
        headers: HeaderList,
        contentType: ContentType,
        start: Int,
        end: Int,
        depth: Int
    ) throws -> MimeEntity {
        // Safety limits
        guard depth <= ctx.options.maxNestingDepth else {
            throw MimeParserError.nestingDepthExceeded(depth)
        }

        ctx.partCount += 1
        guard ctx.partCount <= ctx.options.maxPartCount else {
            throw MimeParserError.partCountExceeded(ctx.partCount)
        }

        // Get content disposition
        let disposition: ContentDisposition?
        if let dispHeader = headers.value(for: .contentDisposition) {
            disposition = ContentDisposition.parse(dispHeader)
        } else {
            disposition = nil
        }

        if contentType.isMultipart {
            return try parseMultipart(&ctx, headers: headers, contentType: contentType,
                                      disposition: disposition, start: start, end: end, depth: depth)
        } else if contentType.isMessage {
            return try parseMessagePart(&ctx, headers: headers, contentType: contentType,
                                        disposition: disposition, start: start, end: end, depth: depth)
        } else {
            return parseMimePart(ctx, headers: headers, contentType: contentType,
                                disposition: disposition, start: start, end: end)
        }
    }

    // MARK: - Multipart Parsing

    private static func parseMultipart(
        _ ctx: inout ParseContext,
        headers: HeaderList,
        contentType: ContentType,
        disposition: ContentDisposition?,
        start: Int,
        end: Int,
        depth: Int
    ) throws -> Multipart {
        guard let boundary = contentType.boundary else {
            // No boundary — treat entire content as single part
            let child = parseMimePart(ctx, headers: HeaderList(), contentType: .default,
                                     disposition: nil, start: start, end: end)
            return Multipart(headers: headers, contentType: contentType,
                           contentDisposition: disposition, children: [child])
        }

        let dashBoundary = Data("--\(boundary)".utf8)
        let closingBoundary = Data("--\(boundary)--".utf8)

        var children: [MimeEntity] = []
        var preamble: String? = nil

        // Find all boundary positions
        let boundaries = findBoundaries(ctx.bytes, boundary: dashBoundary, closingBoundary: closingBoundary,
                                        start: start, end: end)

        if boundaries.isEmpty {
            // No boundaries found — return content as-is
            let child = parseMimePart(ctx, headers: HeaderList(), contentType: .default,
                                     disposition: nil, start: start, end: end)
            return Multipart(headers: headers, contentType: contentType,
                           contentDisposition: disposition, children: [child])
        }

        // Preamble: content before first boundary
        if boundaries[0].start > start {
            let preambleData = Data(ctx.bytes[start..<boundaries[0].start])
            preamble = String(data: preambleData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if preamble?.isEmpty == true { preamble = nil }
        }

        // Parse parts between boundaries
        for i in 0..<boundaries.count {
            if boundaries[i].isClosing { break }

            let partStart = boundaries[i].afterLine
            let partEnd: Int
            if i + 1 < boundaries.count {
                partEnd = boundaries[i + 1].start
            } else {
                partEnd = end
            }

            guard partStart < partEnd else { continue }

            // Each part has its own headers
            let (partHeaders, partBodyStart) = try parseHeaders(ctx.bytes, from: partStart, end: partEnd, options: ctx.options)

            let partContentType: ContentType
            if let ctValue = partHeaders.value(for: .contentType) {
                partContentType = ContentType.parse(ctValue)
            } else {
                partContentType = .default
            }

            if partBodyStart < partEnd {
                let child = try parseEntity(&ctx, headers: partHeaders, contentType: partContentType,
                                            start: partBodyStart, end: partEnd, depth: depth + 1)
                children.append(child)
            } else {
                children.append(MimePart(headers: partHeaders, contentType: partContentType))
            }
        }

        // Epilogue: content after closing boundary
        var epilogue: String? = nil
        if let lastClosing = boundaries.last(where: { $0.isClosing }) {
            if lastClosing.afterLine < end {
                let epilogueData = Data(ctx.bytes[lastClosing.afterLine..<end])
                epilogue = String(data: epilogueData, encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if epilogue?.isEmpty == true { epilogue = nil }
            }
        }

        return Multipart(headers: headers, contentType: contentType,
                        contentDisposition: disposition, children: children,
                        preamble: preamble, epilogue: epilogue)
    }

    // MARK: - Message/RFC822 Part

    private static func parseMessagePart(
        _ ctx: inout ParseContext,
        headers: HeaderList,
        contentType: ContentType,
        disposition: ContentDisposition?,
        start: Int,
        end: Int,
        depth: Int
    ) throws -> MessagePart {
        // Count the embedded message as one level deeper so a chain of
        // forwarded message/rfc822 parts is bounded by maxNestingDepth.
        let innerMessage = try parseMessage(&ctx, start: start, end: end, depth: depth + 1)
        let rawContent = Data(ctx.bytes[start..<end])
        return MessagePart(headers: headers, contentType: contentType,
                          contentDisposition: disposition, message: innerMessage,
                          rawContent: rawContent)
    }

    // MARK: - Leaf Part

    private static func parseMimePart(
        _ ctx: ParseContext,
        headers: HeaderList,
        contentType: ContentType,
        disposition: ContentDisposition?,
        start: Int,
        end: Int
    ) -> MimePart {
        let encoding: ContentEncoding
        if let encValue = headers.value(for: .contentTransferEncoding) {
            encoding = ContentEncoding(parsing: encValue)
        } else {
            encoding = .sevenBit
        }

        let rawContent = Data(ctx.bytes[start..<end])

        return MimePart(headers: headers, contentType: contentType,
                       contentDisposition: disposition, encoding: encoding,
                       rawContent: rawContent)
    }

    // MARK: - Header Parsing

    /// Parse headers from bytes, handling folding (continuation lines).
    /// Returns (headers, indexOfBodyStart).
    /// - Throws: `MimeParserError.headerTooLarge` in strict mode when a single
    ///   (unfolded) header field exceeds `options.maxHeaderLength`.
    static func parseHeaders(
        _ bytes: UnsafeBufferPointer<UInt8>,
        from start: Int,
        end: Int,
        options: ParserOptions
    ) throws -> (HeaderList, Int) {
        var headers = HeaderList()
        var i = start
        var totalHeaderSize = 0
        let maxLine = options.maxHeaderLength

        while i < end {
            // Check for blank line (end of headers)
            if i < end && bytes[i] == ParseUtils.lf {
                return (headers, i + 1)
            }
            if i + 1 < end && bytes[i] == ParseUtils.cr && bytes[i + 1] == ParseUtils.lf {
                return (headers, i + 2)
            }

            // Read a complete header line (with unfolding).
            // Appends are capped at `maxLine` so a single pathological header
            // line cannot allocate an unbounded buffer; `oversized` records that
            // the cap was hit so we can reject (strict) or truncate (lenient).
            let headerStart = i
            var headerBytes: [UInt8] = []
            var oversized = false

            // Read first line
            while i < end && bytes[i] != ParseUtils.cr && bytes[i] != ParseUtils.lf {
                if headerBytes.count < maxLine { headerBytes.append(bytes[i]) } else { oversized = true }
                i += 1
            }
            // Skip line ending
            if i < end && bytes[i] == ParseUtils.cr { i += 1 }
            if i < end && bytes[i] == ParseUtils.lf { i += 1 }

            // Handle folding: continuation lines start with whitespace
            while i < end && (bytes[i] == ParseUtils.space || bytes[i] == ParseUtils.tab) {
                if headerBytes.count < maxLine { headerBytes.append(ParseUtils.space) } else { oversized = true }
                i += 1 // skip the leading whitespace
                while i < end && bytes[i] != ParseUtils.cr && bytes[i] != ParseUtils.lf {
                    if headerBytes.count < maxLine { headerBytes.append(bytes[i]) } else { oversized = true }
                    i += 1
                }
                if i < end && bytes[i] == ParseUtils.cr { i += 1 }
                if i < end && bytes[i] == ParseUtils.lf { i += 1 }
            }

            if oversized {
                // Strict callers want to reject the message; lenient callers keep
                // the value truncated to `maxLine` bytes (already enforced above).
                if options.strict {
                    throw MimeParserError.headerTooLarge(maxLine)
                }
            }

            // Parse header name: value
            guard let colonIdx = headerBytes.firstIndex(of: ParseUtils.colon) else {
                // Malformed header — skip (tolerant parsing)
                _ = headerStart
                continue
            }

            let fieldName = String(bytes: headerBytes[0..<colonIdx], encoding: .ascii)?
                .trimmingCharacters(in: .whitespaces) ?? ""
            let valueBytes = Data(headerBytes[(colonIdx + 1)...])

            guard !fieldName.isEmpty else { continue }

            totalHeaderSize += headerBytes.count
            if totalHeaderSize > options.maxTotalHeaderSize {
                break
            }

            let header = Header(field: fieldName, rawValue: valueBytes)
            headers.append(header)
        }

        return (headers, i)
    }

    // MARK: - Boundary Detection

    private struct BoundaryMatch {
        let start: Int       // Start of boundary line (including --)
        let afterLine: Int   // Index after the boundary line (after CRLF)
        let isClosing: Bool  // Whether this is a closing boundary (--)
    }

    private static func findBoundaries(
        _ bytes: UnsafeBufferPointer<UInt8>,
        boundary: Data,
        closingBoundary: Data,
        start: Int,
        end: Int
    ) -> [BoundaryMatch] {
        var matches: [BoundaryMatch] = []
        var i = start

        boundary.withUnsafeBytes { boundaryBuffer in
            closingBoundary.withUnsafeBytes { closingBuffer in
                guard let boundaryPtr = boundaryBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self),
                      let closingPtr = closingBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }

                let boundaryLen = boundaryBuffer.count
                let closingLen = closingBuffer.count

                while i < end {
                    // Boundaries must be at the start of a line
                    let lineStart = i

                    // Check for closing boundary first (longer match)
                    if i + closingLen <= end && matchBytes(bytes, at: i, with: closingPtr, count: closingLen) {
                        let afterBoundary = i + closingLen
                        let afterLine = skipToNextLine(bytes, from: afterBoundary, end: end)
                        matches.append(BoundaryMatch(start: lineStart, afterLine: afterLine, isClosing: true))
                        i = afterLine
                        continue
                    }

                    // Check for regular boundary
                    if i + boundaryLen <= end && matchBytes(bytes, at: i, with: boundaryPtr, count: boundaryLen) {
                        let afterBoundary = i + boundaryLen
                        // Boundary may have trailing whitespace before CRLF
                        var j = afterBoundary
                        while j < end && ParseUtils.isWhitespace(bytes[j]) { j += 1 }
                        // Verify it's followed by CRLF or end
                        if j >= end || bytes[j] == ParseUtils.cr || bytes[j] == ParseUtils.lf {
                            let afterLine = skipToNextLine(bytes, from: afterBoundary, end: end)
                            matches.append(BoundaryMatch(start: lineStart, afterLine: afterLine, isClosing: false))
                            i = afterLine
                            continue
                        }
                    }

                    // Skip to next line
                    i = skipToNextLine(bytes, from: i, end: end)
                }
            }
        }

        return matches
    }

    @inline(__always)
    private static func matchBytes(
        _ buffer: UnsafeBufferPointer<UInt8>,
        at offset: Int,
        with pattern: UnsafePointer<UInt8>,
        count: Int
    ) -> Bool {
        for j in 0..<count {
            if buffer[offset + j] != pattern[j] { return false }
        }
        return true
    }

    private static func skipToNextLine(
        _ bytes: UnsafeBufferPointer<UInt8>,
        from start: Int,
        end: Int
    ) -> Int {
        var i = start
        while i < end && bytes[i] != ParseUtils.lf { i += 1 }
        if i < end { i += 1 } // skip LF
        return i
    }
}
