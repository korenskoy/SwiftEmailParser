# SwiftEmailParser — Roadmap

Текущее состояние: **MVP готов** (121 тест, 25 файлов исходников, 416 файлов тестовых корпусов из 10 источников).  
Библиотека парсит реальные email-сообщения, включая multipart, вложения, RFC 2047, base64/QP, и обрабатывает malformed input.

### Подключённые тестовые корпуса (327 файлов)

| Источник | Файлов | Лицензия | Что покрывает |
|---|---|---|---|
| miximka/MimeParser | 10 | MIT | Базовые кейсы, binary attachments, QP, enclosed messages |
| Apache mime4j | 32 | Apache-2.0 | Malformed headers, boundaries, base64, nested RFC822 |
| CPython email data | 48 | PSF | Standards compliance, multipart, charset, RFC 2231 |
| stalwartlabs/mail-parser | 54 | Apache-2.0/MIT | Legacy + RFC + thirdparty real-world emails, JSON oracle |
| stalwartlabs malformed | 19 | Apache-2.0/MIT | Intentionally broken emails (19 malformed) |
| Ruby mikel/mail | 97 | MIT | Error emails (28), mime, multi_charset, RFC 2822, attachments |
| GMime (jstedfast) | 7 | LGPL-2.1 | S/MIME, PGP, message/partial, mbox |
| nodemailer/mailparser | 10 | MIT-like | OOM/stack overflow edge cases, delivery status, spam |
| noxxi/mime-is-broken | 50 | MIT | Adversarial/security: hidden content, broken encoding |
| zbateson/mail-mime-parser | 89 | BSD-2 | Systematic numbered progression, regression tests |

### Доступные, но ещё не подключённые корпуса

| Источник | Файлов | Лицензия | Уникальная ценность |
|---|---|---|---|
| Mark Crispin MIME Torture | 1 mbox | Public | Индустриальный стресс-тест (нужен mbox splitter) |
| Ryan Finnie Torture v1.0 | 1 mbox | Public | Signed messages, multipart nesting |
| noxxi/mime-is-broken (полный) | 548 | MIT | Остальные 498 adversarial сообщений |
| stalwartlabs JSON oracle | 99 json | Apache-2.0/MIT | Автоматическое сравнение с ожидаемым результатом |
| ProtonMail jsmimeparser | 26 | — | Encrypted subject, shift-JIS, browser MIME edge cases |
| Thunderbird comm-central | 20+ | MPL-2.0 | ISO-8859-7, attached messages, .eml формат |
| Hunnysoft MIME Samples | ~40 | Free | Cross-MUA interop (Outlook, Netscape, Eudora, PINE) |
| PHP PECL mailparse | 7+ | PHP | RFC 2231, UUencode |
| Perl Email::MIME | 4+ | Artistic+GPL | Nested parts, QP edge cases |
| deuxfleurs-org/eml-codec | ~112 | GPL-3.0 | Nested message/rfc822, overlaps stalwart + own |
| SpamAssassin corpus | ~6,000 | Apache-2.0 | Real spam/ham, header diversity |
| Enron Dataset (CMU) | ~500K | Public domain | Massive scale, real corporate email |
| TREC 2007 Spam | 75,419 | Research | Chronological real-world traffic |
| EPVME-Dataset | 49,136 | GPL-3.0 | Malicious/phishing emails, adversarial MIME |
| Lavabit/messages | ~1.4 GB | — | Meta-corpus: CEAS + Enron + TREC + OpenSSL |

---

## v0.2 — Надёжность и корректность

**Цель:** довести парсер до уровня, где он корректно обрабатывает 99%+ реальной почты.

### Расширение тестовых корпусов
- [ ] Интегрировать Mark Crispin MIME Torture Test (mbox из Mozilla comm-central) — потребуется mbox splitter
- [ ] Добавить Ryan Finnie Torture Test v1.0
- [ ] Подключить оставшиеся 498 файлов noxxi/mime-is-broken
- [ ] Подключить stalwartlabs JSON oracle для автоматического сравнения с ожидаемым результатом
- [x] Добавить zbateson/mail-mime-parser (89 файлов, systematic coverage) ✅
- [ ] Добавить Hunnysoft MIME Samples (cross-MUA interop: Outlook, Eudora, PINE)
- [ ] Довести success rate на всех корпусах до ≥95%

### Roundtrip fidelity
- [ ] Реализовать сериализацию: `MimeMessage → Data` (serialize)
- [ ] Roundtrip тесты: `parse(serialize(parse(m))) == parse(m)` на всех well-formed messages
- [ ] Сохранять raw boundary bytes для byte-for-byte roundtrip (как в MimeKit)

### Парсер: edge cases из исследования
- [ ] RFC 2047: multi-byte символы, разбитые между смежными encoded-words (concat raw bytes → charset decode)
- [ ] RFC 2047: разные charset'ы в последовательности encoded-words
- [ ] RFC 2231: полноценные continuations с charset + language (проверить на реальных письмах)
- [ ] Boundary heuristic detection при отсутствии параметра boundary (сканировать `--` в начале строк)
- [ ] NUL bytes в заголовках (strip или replace)
- [ ] Obsolete header folding (obs-fold: несколько последовательных CRLF+WSP)
- [ ] Headers длиннее 998 символов (реальные DKIM-Signature, Received)

---

## v0.3 — Производительность

**Цель:** оптимизировать парсинг для больших объёмов почты (тысячи сообщений).

### Оптимизации из MimeKit/GMime (Stedfast's playbook)
- [ ] Заменить `Data` на `UnsafeBufferPointer` в hot path парсера (избежать копирований)
- [ ] Sentinel byte technique для boundary detection (как в MimeKit)
- [ ] Lookup-таблица для base64 вместо switch/if (уже есть, но можно SIMD)
- [ ] Бенчмарки: парсинг 1000+ сообщений, сравнение с miximka/MimeParser
- [ ] Lazy header decoding (декодировать RFC 2047 только при обращении, не при парсинге)
- [ ] Streaming/incremental парсинг (для больших сообщений, не загружая всё в память)

### Fuzz-тестирование
- [ ] Настроить libFuzzer target (Swift native integration)
- [ ] MIME dictionary file для фаззера (Content-Type:, boundary=, --, =?utf-8?B?, и т.д.)
- [ ] Seed corpus из всех тестовых корпусов
- [ ] Отдельные fuzz targets: header parsing, body parsing, RFC 2047, base64/QP, address parsing
- [ ] CI pipeline для continuous fuzzing

---

## v0.4 — Криптографические структуры

**Цель:** корректная работа с подписанными и зашифрованными сообщениями (парсинг структуры, без crypto-операций).

### S/MIME
- [ ] `multipart/signed` → извлечение подписанного контента + signature blob
- [ ] `application/pkcs7-mime` (enveloped-data, signed-data) → распознавание типа, извлечение обёрнутого контента
- [ ] `application/x-pkcs7-mime` (legacy alias)
- [ ] Удобный API: `email.signedContent`, `email.signature`

### PGP/MIME
- [ ] `multipart/encrypted` + `application/pgp-encrypted` → извлечение зашифрованных данных
- [ ] `multipart/signed` + `application/pgp-signature` → извлечение подписи
- [ ] Inline PGP (текстовые блоки `-----BEGIN PGP MESSAGE-----`) → детекция

### API для потребителя
- [ ] Protocol `CryptoProvider` — точка расширения для подключения Security.framework / OpenPGP
- [ ] Пример интеграции с CryptoKit / Security.framework в README

---

## v0.5 — HTML модуль (опциональный)

**Цель:** отдельный модуль `SwiftEmailParserHTML` для обработки HTML-писем.

- [ ] Извлечение текста из HTML (strip tags, сохранение ссылок)
- [ ] Разрешение `cid:` URL → inline attachment data
- [ ] Sanitization: удаление опасных тегов (script, iframe, object)
- [ ] Отдельный target в Package.swift, не обязателен для использования ядра

---

## v0.6 — Сериализация и конструирование

**Цель:** создание email-сообщений программно (не только парсинг).

### Builder API
- [ ] `EmailBuilder` — fluent API для конструирования сообщений:
  ```swift
  let email = try EmailBuilder()
      .from("sender@example.com", name: "Sender")
      .to("recipient@example.com")
      .subject("Hello")
      .textBody("Plain text")
      .htmlBody("<p>HTML</p>")
      .attach(filename: "file.pdf", data: pdfData)
      .build()
  ```
- [ ] Автоматический выбор multipart структуры (text+html → alternative, attachments → mixed)
- [ ] RFC 2047 encoding для не-ASCII заголовков
- [ ] Content-Transfer-Encoding автовыбор (7bit для ASCII, base64 для бинарных)

### Сериализация
- [ ] `MimeMessage.serialize() → Data` — raw RFC 5322 output
- [ ] Корректный line wrapping (76 chars для encoded content)
- [ ] Генерация Message-ID и boundary строк

---

## v1.0 — Production Ready

**Цель:** стабильный API, полная документация, CI.

### Стабилизация API
- [ ] Ревью всего public API — зафиксировать контракт
- [ ] Semantic versioning
- [ ] CHANGELOG.md
- [ ] Deprecation policy

### Документация
- [ ] DocC документация для всех public типов
- [ ] Примеры использования в README
- [ ] Примеры: парсинг .eml файла, извлечение вложений, работа с multipart/alternative

### CI/CD
- [ ] GitHub Actions: build + test на macOS
- [ ] Автоматический запуск fuzz-тестов
- [ ] Code coverage отчёт
- [ ] SwiftLint / swift-format integration

### Дифференциальное тестирование
- [ ] Скрипт: парсим корпус нашим парсером + Python `email` module, сравниваем поля
- [ ] Сравнение с GMime (через C-биндинги) на большом mbox (1GB+)
- [ ] Логирование и анализ расхождений

---

## Долгосрочно (post v1.0)

### Расширение платформ
- [ ] Linux support (убрать зависимость от CoreFoundation для charset, использовать ICU или таблицы)
- [ ] iOS/tvOS/watchOS/visionOS support

### Дополнительные форматы
- [ ] mbox парсинг (From_ separated)
- [ ] MS-TNEF (winmail.dat) — по аналогии с MimeKit/Tnef
- [ ] UUEncode декодирование (legacy, но встречается)

### Интеграции
- [ ] SwiftNIO integration (async streaming parser)
- [ ] Пример интеграции с IMAP-клиентом (Cocoanetics/SwiftMail)

---

## Приоритеты

| Приоритет | Версия | Что даёт |
|---|---|---|
| **Критичный** | v0.2 | Корректность на реальной почте |
| **Высокий** | v0.3 | Производительность + безопасность (fuzzing) |
| **Средний** | v0.4 | Подписанные/зашифрованные письма |
| **Средний** | v0.6 | Создание писем (не только парсинг) |
| **Низкий** | v0.5 | HTML обработка |
| **Целевой** | v1.0 | Production-ready релиз |

---

## Архитектурные заметки

### Почему "rewrite inspired by", а не порт MimeKit
- MimeKit — 275 файлов, ~130K строк C#. Ядро (без crypto/tnef/html) — ~60K строк → ~15-25K Swift
- Парсер MimeKit использует ~90 `unsafe byte*` блоков — другая эргономика в Swift
- Async модель: C# дублирует sync/async через partial class, Swift structured concurrency избегает этого
- Charset: `System.Text.Encoding` → `CFStringEncoding` — разные API
- Объектная модель (MimeMessage → MimeEntity → MimePart/Multipart) переносится почти 1:1
- Алгоритмы (boundary detection, RFC 2047, address parsing) — главная ценность, перенесены

### Принципы из MimeKit/GMime (Stedfast)
- Парсить **байты, не строки** ✅ (реализовано)
- Настоящий **токенайзер**, не regex ✅ (реализовано)
- **Roundtrip fidelity** с первого дня ⬜ (v0.2)
- **Workarounds для сломанных encoders** ✅ (реализовано: tolerant base64, QP, headers)
- **Лимиты безопасности** ✅ (nesting, part count, header size)

### Ссылки
- [MimeKit](https://github.com/jstedfast/MimeKit) (MIT) — архитектурный blueprint
- [Jeffrey Stedfast's blog](https://jeffreystedfast.blogspot.com) — RFC 2047, tokenization, optimizations
- [probler_research.md](probler_research.md) — исследование тестирования MIME-парсеров
- [ARCHITECTURE.md](ARCHITECTURE.md) — текущая архитектура
