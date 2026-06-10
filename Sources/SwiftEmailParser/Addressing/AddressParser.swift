import Foundation

/// RFC 5322 email address parser with tolerance for real-world malformed addresses.
public enum AddressParser {
    /// Parse an address list header value (From, To, Cc, etc.).
    public static func parse(_ value: String) -> InternetAddressList {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return InternetAddressList() }

        let data = Data(trimmed.utf8)
        return data.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
                return InternetAddressList()
            }
            let bytes = UnsafeBufferPointer(start: base, count: rawBuffer.count)
            var addresses: [InternetAddress] = []
            var i = 0

            while i < bytes.count {
                i = ParseUtils.skipCFWS(in: bytes, from: i)
                guard i < bytes.count else { break }

                if let (address, nextIdx) = parseAddress(bytes, from: i) {
                    addresses.append(address)
                    i = nextIdx
                } else {
                    // Skip to next comma on parse failure
                    i = skipToComma(bytes, from: i)
                }

                i = ParseUtils.skipCFWS(in: bytes, from: i)
                if i < bytes.count && bytes[i] == ParseUtils.comma {
                    i += 1
                }
            }

            return InternetAddressList(addresses)
        }
    }

    // MARK: - Internal Parsing

    private static func parseAddress(
        _ bytes: UnsafeBufferPointer<UInt8>,
        from start: Int
    ) -> (InternetAddress, Int)? {
        let i = ParseUtils.skipCFWS(in: bytes, from: start)
        guard i < bytes.count else { return nil }

        // Try to parse as: display-name <addr-spec>
        if let result = parseNameAddr(bytes, from: i) {
            return result
        }

        // Try to parse as: group
        if let result = parseGroup(bytes, from: i) {
            return result
        }

        // Try to parse as bare addr-spec
        if let result = parseAddrSpec(bytes, from: i) {
            return result
        }

        return nil
    }

    /// Parse `"Display Name" <user@example.com>` or `Display Name <user@example.com>`
    private static func parseNameAddr(
        _ bytes: UnsafeBufferPointer<UInt8>,
        from start: Int
    ) -> (InternetAddress, Int)? {
        var i = ParseUtils.skipCFWS(in: bytes, from: start)

        // Find angle bracket
        guard let angleIdx = findAngleBracket(bytes, from: i) else { return nil }

        // Everything before < is the display name
        let nameEnd = angleIdx
        let nameBytes = Array(bytes[i..<nameEnd])
        var displayName = String(bytes: nameBytes, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Strip quotes from display name
        if let dn = displayName, dn.hasPrefix("\"") && dn.hasSuffix("\"") && dn.count >= 2 {
            displayName = String(dn.dropFirst().dropLast())
        }

        // Decode RFC 2047 in display name
        if let dn = displayName, !dn.isEmpty {
            displayName = Rfc2047.decode(dn)
        }

        if displayName?.isEmpty == true { displayName = nil }

        // Parse addr-spec inside angle brackets
        i = angleIdx + 1
        i = ParseUtils.skipCFWS(in: bytes, from: i)

        let addrStart = i
        while i < bytes.count && bytes[i] != ParseUtils.closeAngle {
            i += 1
        }
        let addrBytes = Array(bytes[addrStart..<i])
        let address = String(bytes: addrBytes, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if i < bytes.count { i += 1 } // skip >

        return (.mailbox(name: displayName, address: address), i)
    }

    /// Parse `group-name: addr1, addr2 ;`
    private static func parseGroup(
        _ bytes: UnsafeBufferPointer<UInt8>,
        from start: Int
    ) -> (InternetAddress, Int)? {
        // Look for colon that indicates a group
        var i = start
        var colonIdx: Int?

        while i < bytes.count {
            if bytes[i] == ParseUtils.colon {
                colonIdx = i
                break
            }
            if bytes[i] == ParseUtils.openAngle || bytes[i] == ParseUtils.comma {
                break // Not a group
            }
            i += 1
        }

        guard let cIdx = colonIdx else { return nil }

        let nameBytes = Array(bytes[start..<cIdx])
        let groupName = String(bytes: nameBytes, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        // Check if this looks like a group (has @ before colon → probably not a group)
        if groupName.contains("@") { return nil }

        i = cIdx + 1
        var members: [InternetAddress] = []
        var sawSemicolon = false

        while i < bytes.count {
            i = ParseUtils.skipCFWS(in: bytes, from: i)
            if i < bytes.count && bytes[i] == ParseUtils.semicolon {
                i += 1
                sawSemicolon = true
                break
            }
            // RFC 5322 §3.4: group members are mailboxes, never nested groups.
            // Parsing mailboxes directly (instead of the full parseAddress, which
            // also tries parseGroup) prevents unbounded parseGroup↔parseAddress
            // recursion — a header full of colons would otherwise overflow the stack.
            if let (addr, nextIdx) = parseNameAddr(bytes, from: i) ?? parseAddrSpec(bytes, from: i) {
                members.append(addr)
                i = nextIdx
                i = ParseUtils.skipCFWS(in: bytes, from: i)
                if i < bytes.count && bytes[i] == ParseUtils.comma { i += 1 }
            } else {
                break
            }
        }

        // A bare token followed by a colon (e.g. "x:x:x:…") is not a real group:
        // no member parsed and no closing ';'. Returning nil here lets the caller
        // fall through to addr-spec/skipToComma in a single pass — without this,
        // a colon-only header would re-enter parseGroup at every colon, each time
        // re-scanning the rest of the buffer (O(n²) — a CPU DoS). A genuine empty
        // group like "undisclosed-recipients:;" still parses because it has a ';'.
        guard !members.isEmpty || sawSemicolon else { return nil }

        return (.group(name: groupName, members: members), i)
    }

    /// Parse a bare `user@example.com` address.
    private static func parseAddrSpec(
        _ bytes: UnsafeBufferPointer<UInt8>,
        from start: Int
    ) -> (InternetAddress, Int)? {
        var i = start
        let addrStart = i

        // Read until comma, semicolon, close angle, or end
        while i < bytes.count {
            let b = bytes[i]
            if b == ParseUtils.comma || b == ParseUtils.semicolon || b == ParseUtils.closeAngle {
                break
            }
            i += 1
        }

        let addrBytes = Array(bytes[addrStart..<i])
        let raw = String(bytes: addrBytes, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        guard !raw.isEmpty, raw.contains("@") else { return nil }

        return (.mailbox(name: nil, address: raw), i)
    }

    // MARK: - Helpers

    private static func findAngleBracket(
        _ bytes: UnsafeBufferPointer<UInt8>,
        from start: Int
    ) -> Int? {
        var i = start
        var inQuote = false
        while i < bytes.count {
            if bytes[i] == ParseUtils.quote { inQuote.toggle() }
            if !inQuote && bytes[i] == ParseUtils.openAngle { return i }
            if !inQuote && (bytes[i] == ParseUtils.comma || bytes[i] == ParseUtils.semicolon) { return nil }
            i += 1
        }
        return nil
    }

    private static func skipToComma(
        _ bytes: UnsafeBufferPointer<UInt8>,
        from start: Int
    ) -> Int {
        var i = start
        while i < bytes.count && bytes[i] != ParseUtils.comma {
            i += 1
        }
        return i
    }
}
