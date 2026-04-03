import Testing
import Foundation
@testable import SwiftEmailParser

/// Bulk no-crash tests across all downloaded test corpora.
/// Primary goal: the parser must NOT crash on any input, valid or malformed.
/// Secondary goal: track parse success rate for each corpus.
@Suite("Corpus Bulk Tests")
struct CorpusTests {
    // MARK: - Helpers

    private struct CorpusResult: CustomStringConvertible {
        let name: String
        let total: Int
        let parsed: Int
        let failed: Int
        var successRate: Double { total > 0 ? Double(parsed) / Double(total) : 0 }
        var description: String { "\(name): \(parsed)/\(total) (\(Int(successRate * 100))%)" }
    }

    private func parseCorpus(subdirectory: String, extensions: [String] = []) -> CorpusResult {
        let bundle = Bundle.module
        guard let dir = bundle.url(forResource: "Resources/\(subdirectory)", withExtension: nil) else {
            return CorpusResult(name: subdirectory, total: 0, parsed: 0, failed: 0)
        }

        let files: [URL]
        do {
            let all = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            if extensions.isEmpty {
                files = all.filter { !$0.lastPathComponent.hasPrefix(".") }
            } else {
                files = all.filter { extensions.contains($0.pathExtension.lowercased()) }
            }
        } catch {
            return CorpusResult(name: subdirectory, total: 0, parsed: 0, failed: 0)
        }

        var parsed = 0
        var failed = 0
        for file in files {
            guard let data = try? Data(contentsOf: file), !data.isEmpty else { continue }
            do {
                _ = try EmailParser.parse(data: data)
                parsed += 1
            } catch {
                failed += 1
            }
        }
        return CorpusResult(name: subdirectory, total: parsed + failed, parsed: parsed, failed: failed)
    }

    // MARK: - CPython email test data (48 files)

    @Test func cpythonCorpus() {
        let result = parseCorpus(subdirectory: "cpython", extensions: ["txt"])
        #expect(result.total > 0, "No CPython test files found")
        #expect(result.successRate >= 0.80, "\(result)")
    }

    // MARK: - Stalwart mail-parser (54 + 19 malformed)

    @Test func stalwartCorpus() {
        let result = parseCorpus(subdirectory: "stalwart", extensions: ["eml"])
        #expect(result.total > 0, "No Stalwart test files found")
        #expect(result.successRate >= 0.80, "\(result)")
    }

    @Test func stalwartMalformedCorpus() {
        let result = parseCorpus(subdirectory: "stalwart-malformed", extensions: ["eml"])
        #expect(result.total > 0, "No Stalwart malformed test files found")
        // Malformed messages — lower bar, just don't crash
        #expect(result.successRate >= 0.50, "\(result)")
    }

    // MARK: - Ruby mail gem (97 files)

    @Test func rubyMailCorpus() {
        let result = parseCorpus(subdirectory: "ruby-mail", extensions: ["eml"])
        #expect(result.total > 0, "No Ruby mail test files found")
        #expect(result.successRate >= 0.75, "\(result)")
    }

    // MARK: - GMime (7 files)

    @Test func gmimeCorpus() {
        let result = parseCorpus(subdirectory: "gmime")
        #expect(result.total > 0, "No GMime test files found")
        #expect(result.successRate >= 0.50, "\(result)")
    }

    // MARK: - nodemailer/mailparser (10 files)

    @Test func nodemailerCorpus() {
        let result = parseCorpus(subdirectory: "nodemailer", extensions: ["eml"])
        #expect(result.total > 0, "No nodemailer test files found")
        #expect(result.successRate >= 0.70, "\(result)")
    }

    // MARK: - noxxi/mime-is-broken (50 adversarial files)

    @Test func noxxiCorpus() {
        let result = parseCorpus(subdirectory: "noxxi")
        #expect(result.total > 0, "No noxxi test files found")
        // Adversarial corpus — these are intentionally broken. Don't crash = success.
        #expect(result.successRate >= 0.30, "\(result)")
    }

    // MARK: - zbateson/mail-mime-parser (90 files)

    @Test func zbatesonCorpus() {
        let result = parseCorpus(subdirectory: "zbateson")
        #expect(result.total > 0, "No zbateson test files found")
        #expect(result.successRate >= 0.75, "\(result)")
    }

    // MARK: - Summary across all corpora

    @Test func allCorpusSummary() {
        let corpora = [
            parseCorpus(subdirectory: "miximka", extensions: ["txt"]),
            parseCorpus(subdirectory: "mime4j", extensions: ["msg"]),
            parseCorpus(subdirectory: "cpython", extensions: ["txt"]),
            parseCorpus(subdirectory: "stalwart", extensions: ["eml"]),
            parseCorpus(subdirectory: "stalwart-malformed", extensions: ["eml"]),
            parseCorpus(subdirectory: "ruby-mail", extensions: ["eml"]),
            parseCorpus(subdirectory: "gmime"),
            parseCorpus(subdirectory: "nodemailer", extensions: ["eml"]),
            parseCorpus(subdirectory: "noxxi"),
            parseCorpus(subdirectory: "zbateson"),
        ]

        var totalParsed = 0
        var totalFiles = 0
        for corpus in corpora {
            totalParsed += corpus.parsed
            totalFiles += corpus.total
        }

        let overallRate = totalFiles > 0 ? Double(totalParsed) / Double(totalFiles) : 0
        // Overall we expect at least 75% success across all corpora
        #expect(overallRate >= 0.75, "Overall: \(totalParsed)/\(totalFiles) (\(Int(overallRate * 100))%)")
    }
}
