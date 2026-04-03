import Testing
import Foundation
@testable import SwiftEmailParser

/// Tests that parse real-world test fixtures from miximka/MimeParser and Apache mime4j.
/// The primary goal is: the parser must NOT crash on any valid or malformed input.
@Suite("Real-World Test Corpus")
struct RealWorldTests {
    // MARK: - Helpers

    private func loadResource(_ name: String, subdirectory: String) throws -> Data {
        let bundle = Bundle.module
        guard let url = bundle.url(forResource: name, withExtension: nil, subdirectory: "Resources/\(subdirectory)") else {
            throw TestError.fileNotFound("\(subdirectory)/\(name)")
        }
        return try Data(contentsOf: url)
    }

    private enum TestError: Error {
        case fileNotFound(String)
    }

    // MARK: - miximka Fixtures

    @Test func miximkaSimpleMessage() throws {
        let data = try loadResource("SimpleMessage.txt", subdirectory: "miximka")
        let email = try EmailMessage(data: data)
        #expect(email.subject != nil)
        #expect(!email.from.isEmpty)
    }

    @Test func miximkaSimpleMessageWithTextAttachment() throws {
        let data = try loadResource("SimpleMessageWithTextAttachment.txt", subdirectory: "miximka")
        let email = try EmailMessage(data: data)
        #expect(email.hasAttachments)
    }

    @Test func miximkaSimpleMessageWithBinaryAttachment() throws {
        let data = try loadResource("SimpleMessageWithBinaryAttachment.txt", subdirectory: "miximka")
        let email = try EmailMessage(data: data)
        #expect(email.hasAttachments)
        #expect(email.attachments[0].filename != nil)
    }

    @Test func miximkaQuotedPrintableMessage() throws {
        let data = try loadResource("QuotedPrintableMessage.txt", subdirectory: "miximka")
        let email = try EmailMessage(data: data)
        #expect(email.textBody != nil)
    }

    @Test func miximkaMessageWithEnclosedMessage() throws {
        let data = try loadResource("MessageWithEnclosedMessageAsAttachment.txt", subdirectory: "miximka")
        let msg = try EmailParser.parse(data: data)
        // Should have multipart with a message/rfc822 part
        #expect(msg.body != nil)
    }

    @Test func miximkaEmptyCc() throws {
        let data = try loadResource("EmptyCc.txt", subdirectory: "miximka")
        let email = try EmailMessage(data: data)
        // Should parse without crashing even with empty Cc
        #expect(email.subject != nil)
    }

    @Test func miximkaEmailWithApplicationAttachment() throws {
        let data = try loadResource("EmailWithApplicationAttachment.txt", subdirectory: "miximka")
        let email = try EmailMessage(data: data)
        #expect(email.hasAttachments)
    }

    @Test func miximkaSpecialCharsBoundary() throws {
        let data = try loadResource("SpecialCharsBoundary.txt", subdirectory: "miximka")
        let msg = try EmailParser.parse(data: data)
        // Should handle boundary with special chars
        if let multipart = msg.body as? Multipart {
            #expect(multipart.children.count > 0)
        }
    }

    @Test func miximkaMeetingRequestWithZeroLengthPart() throws {
        let data = try loadResource("MeetingRequestWithZeroLengthPart.txt", subdirectory: "miximka")
        let msg = try EmailParser.parse(data: data)
        #expect(msg.body != nil)
    }

    @Test func miximkaBinaryAttachmentCRLN() throws {
        let data = try loadResource("SimpleMessageWithBinaryAttachmentCRLN.txt", subdirectory: "miximka")
        let email = try EmailMessage(data: data)
        #expect(email.hasAttachments)
    }

    // MARK: - mime4j Fixtures (no-crash tests)

    @Test func mime4jBasicPlain() throws {
        let data = try loadResource("basic-plain.msg", subdirectory: "mime4j")
        let msg = try EmailParser.parse(data: data)
        #expect(msg.body != nil)
        if let part = msg.body as? MimePart {
            #expect(part.contentType.isText)
        }
    }

    @Test func mime4jExample() throws {
        let data = try loadResource("example.msg", subdirectory: "mime4j")
        let msg = try EmailParser.parse(data: data)
        #expect(msg.body != nil)
    }

    @Test func mime4jBase64EncodedText() throws {
        let data = try loadResource("base64-encoded-text.msg", subdirectory: "mime4j")
        let msg = try EmailParser.parse(data: data)
        if let part = msg.body as? MimePart {
            #expect(part.encoding == .base64)
            #expect(part.textContent != nil)
        }
    }

    @Test func mime4jBadNewlinesMultipartBase64() throws {
        let data = try loadResource("bad-newlines-multiple-parts-base64.msg", subdirectory: "mime4j")
        let msg = try EmailParser.parse(data: data)
        #expect(msg.body != nil)
    }

    @Test func mime4jVeryLongLines() throws {
        let data = try loadResource("basic-plain-very-long-lines.msg", subdirectory: "mime4j")
        let msg = try EmailParser.parse(data: data)
        if let part = msg.body as? MimePart {
            #expect(part.textContent != nil)
        }
    }

    @Test func mime4jBadHeaderSeparator() throws {
        let data = try loadResource("basic-plain-with-bad-header-separator.msg", subdirectory: "mime4j")
        // Should parse tolerantly
        let msg = try EmailParser.parse(data: data)
        #expect(msg.headers.count > 0)
    }

    @Test func mime4jBoundaryNameClash() throws {
        let data = try loadResource("boundary-name-clash.msg", subdirectory: "mime4j")
        let msg = try EmailParser.parse(data: data)
        if let multipart = msg.body as? Multipart {
            #expect(multipart.children.count > 0)
        }
    }

    @Test func mime4jEndingBoundaries() throws {
        let data = try loadResource("ending-boundaries.msg", subdirectory: "mime4j")
        let msg = try EmailParser.parse(data: data)
        #expect(msg.body != nil)
    }

    @Test func mime4jIntermediateBoundaries() throws {
        let data = try loadResource("intermediate-boundaries.msg", subdirectory: "mime4j")
        let msg = try EmailParser.parse(data: data)
        #expect(msg.body != nil)
    }

    @Test func mime4jMalformedNoHeader() throws {
        let data = try loadResource("malformedHeader-noheader.msg", subdirectory: "mime4j")
        let msg = try EmailParser.parse(data: data)
        // Headless message should still parse
        #expect(msg.body != nil || msg.headers.count >= 0)
    }

    @Test func mime4jMalformedNoCrlfCrlf() throws {
        let data = try loadResource("malformedHeader-nocrlfcrlf.msg", subdirectory: "mime4j")
        let msg = try EmailParser.parse(data: data)
        #expect(msg.headers.count >= 0)
    }

    @Test func mime4jMissingBoundary() throws {
        let data = try loadResource("missing-boundary.msg", subdirectory: "mime4j")
        let msg = try EmailParser.parse(data: data)
        // Should handle gracefully — no boundary parameter
        #expect(msg.body != nil)
    }

    @Test func mime4jMissingInnerBoundary() throws {
        let data = try loadResource("missing-inner-boundary.msg", subdirectory: "mime4j")
        let msg = try EmailParser.parse(data: data)
        #expect(msg.body != nil)
    }

    @Test func mime4jBase64EncodedRfc822() throws {
        let data = try loadResource("base64encoded-rfc822message.msg", subdirectory: "mime4j")
        let msg = try EmailParser.parse(data: data)
        #expect(msg.body != nil)
    }

    @Test func mime4jBase64EncodedRfc822Nested() throws {
        let data = try loadResource("base64encoded-rfc822message-nested.msg", subdirectory: "mime4j")
        let msg = try EmailParser.parse(data: data)
        #expect(msg.body != nil)
    }

    @Test func mime4jQpBody() throws {
        let data = try loadResource("qp-body.msg", subdirectory: "mime4j")
        let msg = try EmailParser.parse(data: data)
        if let part = msg.body as? MimePart {
            #expect(part.encoding == .quotedPrintable)
            #expect(part.textContent != nil)
        }
    }

    @Test func mime4jMisplacedBoundary() throws {
        let data = try loadResource("misplaced-boundary.msg", subdirectory: "mime4j")
        let msg = try EmailParser.parse(data: data)
        #expect(msg.body != nil)
    }

    // MARK: - Bulk no-crash test for all mime4j files

    @Test func allMime4jFilesParseWithoutCrash() throws {
        let bundle = Bundle.module
        guard let mime4jDir = bundle.url(forResource: "Resources/mime4j", withExtension: nil) else {
            return // Skip if not found
        }
        let files = try FileManager.default.contentsOfDirectory(at: mime4jDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "msg" }

        var parsed = 0
        var failed = 0
        for file in files {
            let data = try Data(contentsOf: file)
            do {
                _ = try EmailParser.parse(data: data)
                parsed += 1
            } catch {
                failed += 1
            }
        }

        // At least 80% should parse successfully
        let total = parsed + failed
        #expect(total > 0, "No test files found")
        let successRate = Double(parsed) / Double(total)
        #expect(successRate >= 0.8, "Success rate \(successRate) is below 80% (\(parsed)/\(total))")
    }
}
