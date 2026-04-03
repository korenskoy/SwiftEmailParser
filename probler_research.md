# Testing a Swift MIME parser: corpora, edge cases, and battle-tested strategies

**The most effective way to harden a custom MIME parser is to combine curated test corpora from mature open-source parsers with fuzzing, differential testing, and a comprehensive edge-case checklist.** No single resource covers everything, but the ecosystem offers rich materials: Mark Crispin's MIME Torture Test (the industry gold standard since the 1990s), Jeffrey Stedfast's MimeKit/GMime test suites (distilled from 24+ years of real-world parsing), the `noxxi/mime-is-broken` toolkit (purpose-built broken MIME generator), and large real-world corpora like SpamAssassin and Enron. Swift's built-in libFuzzer integration makes crash-testing straightforward, and property-based testing via SwiftCheck can verify roundtrip fidelity. Below is a practical roadmap organized by what to test, what to test with, and how to build coverage systematically.

---

## The essential test corpora every MIME parser should face

**Mark Crispin's MIME Torture Test** remains the starting point. Written by the creator of the IMAP protocol, it contains ~30 deeply nested parts exercising `multipart/mixed`, `multipart/alternative`, `message/rfc822` encapsulation, base64-encoded audio, and complex BODYSTRUCTURE scenarios. The original lived at `ftp://ftp.cac.washington.edu/mail/` and is mirrored in Mozilla's comm-central repository at `mailnews/mime/jsmime/test/unit/data/mime-torture`. Python's email module references it as `crispin-torture.txt` in `Lib/test/test_email/`.

**Ryan Finnie's MIME Torture Test v1.0** supplements Crispin's original with modern MIME features: `multipart/signed` → `multipart/mixed` → `multipart/related` → `multipart/alternative` nesting (5 levels deep), conflicting `filename` vs `name` attributes, missing filenames requiring `Content-Description` fallback, inline images via `cid:` references with `disposition: attachment`, and PGP-signed messages. Available at `github.com/antoviaque/mail/blob/master/test/mime/rf-mime-torture-test-1.0.mbox`.

**`noxxi/mime-is-broken`** is the single most relevant test-generation toolkit. This GitHub repository contains pre-generated Maildirs with deliberately broken MIME messages, tools for creating broken mail programmatically, and test cases covering hidden content via MIME tricks, hidden filenames, and encoding edge cases. Each test case includes metadata describing the expected content.

For volume testing, two large corpora stand out:

- **SpamAssassin Public Corpus** (`spamassassin.apache.org/old/publiccorpus/`): ~6,000+ messages across easy_ham, hard_ham, and spam categories. The "hard_ham" category contains complex MIME structures and encoding tricks. Also available on HuggingFace (`talby/spamassassin`) and Kaggle.
- **Enron Email Dataset** (`cs.cmu.edu/~enron/enron_mail_20150507.tgz`): **500,000 messages** from 150 users, reflecting real corporate email diversity from Outlook, Lotus Notes, and other clients. The CMU version strips attachments but preserves headers and MIME structure.

---

## Parser test suites worth stealing from

The richest test suites come from parsers that have survived decades of real-world email. Here are the most valuable, ranked by relevance to a Swift MIME parser:

**MimeKit (.NET) and GMime (C)** — both by Jeffrey Stedfast — represent the gold standard. MimeKit's tests live at `github.com/jstedfast/MimeKit` under `UnitTests/`, with test data in `UnitTests/TestData/messages/`. GMime's test vectors are in `tests/test-mime.c` and cover RFC 2231 parameter encoding, Content-Transfer-Encoding constraint selection, Message-ID parsing, and byte-for-byte roundtrip verification. **MimeFoundation** (`github.com/migueldeicaza/MimeFoundation`), Miguel de Icaza's Swift port of MimeKit, is the most directly relevant Swift reference — its test patterns mirror MimeKit's comprehensive suite.

**Apache James mime4j** (`github.com/apache/james-mime4j`) provides the best structured test data. The directories `core/src/test/resources/testmsgs/` and `core/src/test/resources/mimetools-testmsgs/` contain `.msg` files paired with `.xml` expected-output files, enabling automated comparison. Edge cases include headless messages, obsolete RFC 822 syntax, RFC 2231 continuations, and RFC 6532 internationalized headers.

**CPython's email module** tests (`github.com/python/cpython/tree/main/Lib/test/test_email/data`) contain **46+ numbered test messages** (`msg_01.txt` through `msg_46.txt`) covering bad Content-Type parameters, RFC 2231 continuation sorting, non-ASCII headers with broken charsets, `message/delivery-status` reports, and boundary edge cases. The `email.errors` module documents a taxonomy of defects: `NoBoundaryInMultipartDefect`, `InvalidBase64PaddingDefect`, `InvalidBase64CharactersDefect`, `MultipartInvariantViolationDefect`, and others — useful as a checklist.

**Dovecot** (`github.com/dovecot/core`) focuses on security-critical edge cases. Its `src/lib-mail/test-message-parser.c` tests truncated MIME handling, maximum nested/total MIME part limits, header block size limits (**50MB default**), and includes regression tests for **CVE-2020-12100** (stack overflow via excessive MIME parts). The `test-rfc2231-parser.c` covers RFC 2231 parameter parsing specifically.

**Swift-specific libraries** with test fixtures include:

- **miximka/MimeParser** (`github.com/miximka/MimeParser`): Tests in `Tests/MimeParserTests/Resources/` with fixtures for application attachments, zero-length parts, enclosed messages, quoted-printable, and simple messages.
- **apple/swift-nio-imap** (`github.com/apple/swift-nio-imap`): Not a MIME parser, but its extensive IMAP protocol parsing tests are directly relevant for the IMAP layer.

**No formal RFC compliance test suite exists** for MIME (RFC 2045–2049) or RFC 5322 — the IETF does not publish official conformance test vectors for email specifications. The de facto compliance strategy is to aggregate test cases from MimeKit, GMime, CPython, and mime4j, which collectively cover all the relevant RFCs.

---

## A comprehensive edge-case checklist for MIME parsing

### Charset and encoding traps

The most pervasive charset problem is **Windows-1252 vs ISO-8859-1 confusion**. These encodings differ only in the `0x80–0x9F` range, where ISO-8859-1 maps to useless C1 control codes while Windows-1252 maps to curly quotes, em-dashes, and the euro sign. Many emails declare `charset=iso-8859-1` but contain Windows-1252 characters. The WHATWG Encoding Standard now mandates treating ISO-8859-1 labels as Windows-1252. GMime's `GMimeFilterWindows` implements exactly this detection. Build a comprehensive charset alias table: `utf8`↔`utf-8`, `latin1`↔`iso-8859-1`↔`iso_8859-1`, `cp1252`↔`windows-1252`.

**RFC 2047 encoded-words** are deceptively complex. Adjacent encoded-words separated by whitespace must have that whitespace ignored (RFC 2047 §6.2), so `=?utf-8?Q?Hello?= =?utf-8?Q?_World?=` decodes to `Hello World`, not `Hello  World`. Multi-byte characters split across adjacent encoded-words — technically forbidden — happen in practice and must be handled by concatenating raw bytes before charset decoding. Each encoded-word in a sequence may use a different charset. Stedfast's blog post "Why decoding rfc2047-encoded headers is hard" documents two distinct decoding modes (phrases vs. unstructured text) that most parsers miss.

**Base64 decoders** must accept lines longer than 76 characters, missing `=` padding, no line breaks at all (one continuous line), and non-base64 characters interspersed (RFC 2045 says ignore them). **Quoted-printable** traps include soft line breaks (`=` before CRLF), invalid hex sequences (`=ZZ` — pass through literally), lowercase hex digits (`=e9` = `=E9`), and trailing whitespace before soft breaks.

### Multipart structure minefields

**Missing closing boundaries** are common. Thunderbird bug #564755 documented Exchange Server returning incorrect `RFC822.SIZE` values, causing truncated IMAP fetches that lose the closing `--boundary--`. Your parser must treat EOF as an implicit closing boundary. **Missing boundary parameters** require heuristic detection — scan for lines starting with `--`. **Boundary trailing whitespace** is explicitly allowed by RFC 2046 §5.1.1 (transport-padding).

**Deeply nested MIME is a denial-of-service vector.** Perl's Email::MIME had CVE-2024-4140 because a boundary needs only 4 bytes (`--a\n`), allowing a small message to create enormous parse trees. Dovecot had CVE-2020-12100 from excessive MIME parts causing stack overflow. Stalwart Mail Server had CVE-2026-26312 from cyclical references in nested `message/rfc822` parts. **Implement configurable limits**: Courier-MTA limits to 30 nesting levels and 300 total parts. Use iterative (not recursive) parsing to avoid stack overflows.

### Header parsing pitfalls

Real `DKIM-Signature:`, `Received:`, and `Authentication-Results:` headers routinely exceed RFC 5322's 998-character line limit. Header folding uses CRLF followed by SP or HTAB — some parsers only handle spaces. Obsolete folding syntax (`obs-fold` in RFC 5322 §4.2) allows multiple consecutive folds. NUL bytes appear in headers from old systems. Raw non-ASCII bytes appear in headers without RFC 2047 encoding — attempt UTF-8 decode, then fall back to Windows-1252. Go's `net/mail` had bug #58862 because it reused HTTP header validation that rejected characters valid in email headers (like `/`, `*`, `[`, `]`).

### IMAP-specific hazards

IMAP literals (`{N}\r\n` followed by exactly N bytes) may contain binary data including NUL bytes and bare CRLFs. The literal byte count may not match actual message size — Exchange servers are notorious for wrong `RFC822.SIZE`. FETCH response item ordering is not guaranteed (RFC 3501 §6.4.8): UID may come before or after BODY data. Unsolicited responses (`* 3555 EXISTS`) can appear between FETCH responses. Mailbox names use Modified UTF-7 encoding (RFC 3501 §5.1.3), which has known quirks in encoding algorithms.

---

## Building systematic test coverage: tools and methodology

### Fuzzing with Swift's built-in libFuzzer

Swift has **native libFuzzer integration** via the compiler. Create a fuzz target:

```swift
@_cdecl("LLVMFuzzerTestOneInput")
public func test(_ start: UnsafeRawPointer, _ count: Int) -> CInt {
    let bytes = UnsafeRawBufferPointer(start: start, count: count)
    autoreleasepool { _ = try? MIMEParser.parse(Data(bytes)) }
    return 0
}
```

Compile with `swiftc -sanitize=fuzzer,address -parse-as-library`. Create a **MIME dictionary file** containing tokens like `Content-Type:`, `multipart/`, `boundary=`, `--`, `\r\n`, `=?utf-8?B?`, `=?`, `?=` to guide the fuzzer toward structurally interesting inputs. Seed the corpus with real emails from SpamAssassin and the torture tests. Create **separate fuzz targets** for header parsing, body parsing, RFC 2047 decoding, base64/QP decoding, and boundary detection.

### Differential testing against reference parsers

Parse the same corpus through your Swift parser and 2–3 reference implementations, comparing extracted fields (From, To, Subject, Content-Type, body text, attachment count/names). The best reference parsers are **GMime** (C, most battle-tested), **Python's email module** (easy to script), and **MimeKit** (closest architecture to a Swift parser). Flag disagreements for manual review. Automate as CI regression tests.

### Property-based testing with SwiftCheck

**SwiftCheck** (`github.com/typelift/SwiftCheck`) is the most mature QuickCheck port for Swift. **PropertyBased** is a newer option designed for Swift Testing. The critical property to verify is **roundtrip fidelity**: `serialize(parse(rawBytes)) == rawBytes` for well-formed messages. Stedfast explicitly designed MimeKit/GMime around this invariant. Additional properties: idempotence (parsing twice produces identical results), bounded memory (O(n) with input size), bounded time (O(n)), and no-crash on arbitrary input.

### Stedfast's methodology — the practitioner's blueprint

Jeffrey Stedfast's blog posts are essential reading for any MIME parser author. Key insights distilled from 24+ years of GMime/MimeKit development:

- **Parse bytes, not strings** — essential for handling undeclared 8-bit text without charset information
- **Use a real tokenizer**, never regex or `String.split()` — his benchmarks showed regex-based parsing was **65× slower**
- **Design for byte-for-byte roundtrip** from day one — `parse(serialize(parse(m))) == parse(m)`
- **Test against a large real-world mbox** — Stedfast uses a 1.2–2GB mbox with 15,000–30,000 messages
- **Implement workarounds for broken encoders** — real email is messy; strict-only parsing is useless

His blog at `jeffreystedfast.blogspot.com` includes critical posts on RFC 2047 decoding complexity (August 2013), why ReadLine-based parsing is fundamentally flawed (September 2013), and MimeKit's optimization techniques including sentinel bytes and SIMD-style bit-twiddling (September–October 2013).

---

## Conclusion

The most efficient path to a robust Swift MIME parser combines three layers: **a curated regression suite** (Crispin + Finnie torture tests, mime4j test messages, CPython's msg_*.txt files, `noxxi/mime-is-broken`), **automated discovery** (libFuzzer with MIME dictionary and real-email seed corpus), and **correctness validation** (differential testing against GMime/Python, property-based roundtrip testing with SwiftCheck). MimeFoundation — the Swift port of MimeKit — is the closest architectural reference and its test patterns translate directly. The three most dangerous edge-case categories are deeply nested MIME (a recurring CVE source), RFC 2047 encoded-word sequences (where almost every parser has bugs), and charset mislabeling (where Windows-1252/ISO-8859-1 confusion is universal). Defensive limits on nesting depth, part count, and header size are not optional — they are security requirements proven by a two-decade trail of CVEs from Sendmail through Dovecot to Stalwart.
