import Testing
import Foundation
@testable import SwiftEmailParser

/// Tests that unpack ZIP archives from Resources, parse all emails inside,
/// then clean up the extracted files. Archives remain untouched.
@Suite("Archive Corpus Tests")
struct ArchiveCorpusTests {
    // MARK: - EPVME (malicious email dataset, ~49K emails in 8 ZIPs)

    @Test func epvmeArchives() throws {
        let bundle = Bundle.module
        guard let archiveDir = bundle.url(forResource: "Resources/epvme", withExtension: nil) else {
            #expect(Bool(false), "EPVME archive directory not found")
            return
        }

        let zips = try FileManager.default.contentsOfDirectory(at: archiveDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "zip" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        #expect(!zips.isEmpty, "No EPVME ZIP archives found")

        var totalParsed = 0
        var totalFailed = 0
        var totalFiles = 0

        for zip in zips {
            let (parsed, failed, count) = try parseZipArchive(zip)
            totalParsed += parsed
            totalFailed += failed
            totalFiles += count
        }

        let successRate = totalFiles > 0 ? Double(totalParsed) / Double(totalFiles) : 0
        // Malicious emails may have intentionally broken MIME — 50% is acceptable
        #expect(successRate >= 0.50,
                "EPVME overall: \(totalParsed)/\(totalFiles) (\(Int(successRate * 100))%)")
    }

    // MARK: - Helpers

    /// Unzip an archive to a temp directory, parse all .eml files, then clean up.
    /// Returns (parsed, failed, total).
    private func parseZipArchive(_ zipURL: URL) throws -> (Int, Int, Int) {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftEmailParserTest-\(UUID().uuidString)")

        defer {
            try? FileManager.default.removeItem(at: tempDir)
        }

        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        // Unzip using /usr/bin/unzip
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-q", "-o", zipURL.path, "-d", tempDir.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            return (0, 0, 0)
        }

        // Find all .eml files recursively
        let enumerator = FileManager.default.enumerator(
            at: tempDir,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )

        var parsed = 0
        var failed = 0

        while let fileURL = enumerator?.nextObject() as? URL {
            guard fileURL.pathExtension.lowercased() == "eml" else { continue }
            guard let data = try? Data(contentsOf: fileURL), !data.isEmpty else { continue }

            do {
                _ = try EmailParser.parse(data: data)
                parsed += 1
            } catch {
                failed += 1
            }
        }

        return (parsed, failed, parsed + failed)
    }
}
