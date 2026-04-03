# SwiftEmailParser — Архитектура и план реализации

## Цель проекта

Полноценный Swift-пакет для парсинга email-сообщений (RFC 5322 / MIME), вдохновлённый архитектурой MimeKit (C#, MIT лицензия). Не порт, а **переписывание с использованием Swift-идиом** и лучших архитектурных решений MimeKit.

## Платформа и требования

- macOS 15+, Swift 6.3
- Zero или минимальные зависимости
- Синхронный throwing API (`let message = try EmailParser.parse(data)`)
- Покрытие тестами на реальных корпусах email

---

## Архитектура: два слоя

### Слой 1 — MIME-парсер (низкоуровневый)

Побайтовый state-machine парсер, вдохновлённый MimeKit `MimeReader` + `MimeParser`.

**Ключевые типы:**

| Тип | Описание |
|-----|----------|
| `MIMEDocument` | Корень распарсенного MIME-дерева |
| `MIMEEntity` | Базовый протокол для всех MIME-частей |
| `MIMEPart` | Листовая часть (text/plain, image/png и т.д.) |
| `Multipart` | Контейнер multipart/* с дочерними частями |
| `MessagePart` | Вложенное message/rfc822 |
| `Header` | Отдельный заголовок (имя + raw bytes + parsed value) |
| `HeaderList` | Коллекция заголовков |
| `ContentType` | Распарсенный Content-Type с параметрами |
| `ContentDisposition` | Распарсенный Content-Disposition |
| `ParameterList` | Список MIME-параметров (RFC 2231 continuations) |

### Слой 2 — Email-модель (высокоуровневый)

Удобная обёртка с computed properties для типичных задач.

| Тип | Описание |
|-----|----------|
| `EmailMessage` | Высокоуровневое представление письма |
| `EmailAddress` | Адрес (display name + address) |
| `EmailAddressList` | Список адресов (RFC 5322 mailbox/group) |
| `Attachment` | Удобная обёртка для вложений |

**API:**
```swift
let message = try EmailParser.parse(data: rawBytes)

message.subject        // String?
message.from           // [EmailAddress]
message.to             // [EmailAddress]
message.cc             // [EmailAddress]
message.date           // Date?
message.messageId      // String?
message.textBody       // String? — первый text/plain
message.htmlBody       // String? — первый text/html
message.attachments    // [Attachment]
message.mimeDocument   // MIMEDocument — доступ к низкому уровню
```

---

## Подсистемы

### Парсер (ядро)

- **State machine**: Initialized → Headers → Content → Boundary → Complete
- **Побайтовый** (Data / UnsafeRawBufferPointer), не строки — критично для 8-bit текста
- **Boundary detection**: стек маркеров для вложенных multipart
- **Лимиты безопасности**: max nesting depth (30), max parts (300), max header size (64KB)

### Кодировки (Content-Transfer-Encoding)

| Кодировка | Приоритет |
|-----------|-----------|
| Base64 | P0 |
| Quoted-Printable | P0 |
| 7bit / 8bit / binary | P0 |
| UUEncode | P2 (опционально) |

### Charset декодирование

- UTF-8 (основной)
- ISO-8859-1, Windows-1252 (с автодетектом путаницы между ними)
- Остальные через `CFStringEncoding`
- Таблица алиасов charset-имён

### RFC 2047 (encoded-words в заголовках)

- `=?charset?B?base64?=` и `=?charset?Q?quoted-printable?=`
- Обработка сломанных encoded-words (реальная почта полна ошибок)

### Адресный парсер (RFC 5322)

- Mailbox: `"Display Name" <user@example.com>`
- Group: `group-name: addr1, addr2;`
- Толерантность к невалидному вводу (как в MimeKit)

### Криптографические структуры (без crypto-операций)

Корректное распознавание и парсинг структуры:

| Content-Type | Действие |
|---|---|
| `multipart/signed` | Извлечь подписанную часть + signature |
| `multipart/encrypted` | Извлечь зашифрованную часть |
| `application/pkcs7-mime` | Распознать как S/MIME контейнер |
| `application/pgp-encrypted` | Распознать как PGP контейнер |

Криптографические операции (верификация, расшифровка) — **не входят в scope**. Потребитель может использовать Security.framework, получив нужные байты через API парсера.

### HTML

**Не входит в scope ядра.** Парсер отдаёт raw HTML через `htmlBody`. Конвертация HTML → текст — задача потребителя (NSAttributedString, WebKit и т.д.). Возможен отдельный модуль `SwiftEmailParserHTML` в будущем.

---

## Тестовая стратегия

### Тестовые корпуса

| Источник | Файлов | Применение |
|----------|--------|------------|
| Apache mime4j testmsgs | 80 | Основной — есть .xml oracle-файлы |
| noxxi/mime-is-broken | 548 | Adversarial / security |
| Mozilla Crispin torture | 1 mbox | Стресс-тест глубокой вложенности |
| CPython email test data | 48 | Standards compliance |
| miximka/MimeParser fixtures | 10 | Swift-native базовые кейсы |
| Ryan Finnie torture | 1 mbox | Smoke test |

### Уровни тестирования

1. **Unit-тесты** — каждый компонент: base64, QP, RFC 2047, адреса, Content-Type, charset
2. **Интеграционные тесты** — полный парсинг реальных писем из корпусов
3. **Edge-case тесты** — из чеклиста исследования (missing boundaries, deep nesting, charset confusion)
4. **Roundtrip тесты** — `parse(serialize(parse(m))) == parse(m)`
5. **Fuzz-тесты** — libFuzzer с MIME-словарём (позже)

---

## Что берём из MimeKit (MIT лицензия)

- **Иерархия типов**: MimeMessage → MimeEntity → MimePart / Multipart / MessagePart
- **State machine дизайн** парсера (MimeReader + MimeParser)
- **Алгоритм boundary detection** (стек маркеров)
- **RFC 2047 декодирование** (правила обработки сломанного ввода)
- **Адресный парсер** (толерантность к невалидным адресам)
- **Тестовые кейсы**

## Что переписываем по-своему

- Парсер: Swift `Data` / `UnsafeBufferPointer` вместо C# `unsafe byte*`
- Async: Swift structured concurrency вместо partial class дублирования
- Charset: `CFStringEncoding` вместо `System.Text.Encoding`
- Нет sync/async дублирования — одна реализация

---

## Оценка объёма

| Компонент | Строк Swift (оценка) |
|-----------|---------------------|
| Парсер (state machine + reader) | 3,000–4,000 |
| Модель данных | 2,000–3,000 |
| Кодировки (base64, QP, charset) | 1,500–2,000 |
| RFC 2047 + адресный парсер | 1,500–2,000 |
| Высокоуровневый API (EmailMessage) | 500–1,000 |
| **Итого** | **~8,500–12,000** |
| Тесты | 3,000–5,000 |

---

## Фазы реализации

### Фаза 1 — Фундамент
- Модели данных (все типы)
- Побайтовый лексер (разделение заголовков и тела)
- Парсинг заголовков (folding, raw → structured)
- RFC 2047 encoded-words

### Фаза 2 — MIME-движок
- Content-Type / Content-Disposition парсинг
- Base64 и Quoted-Printable декодеры
- Multipart парсинг (state machine + boundary detection)
- Charset декодирование
- message/rfc822 рекурсивный парсинг

### Фаза 3 — Высокоуровневый API + Crypto-структуры
- EmailMessage обёртка
- Умное извлечение attachments
- Распознавание multipart/signed, multipart/encrypted

### Фаза 4 — Тесты и hardening
- Unit-тесты на каждый компонент
- Интеграционные тесты на корпусах
- Edge-case и roundtrip тесты
- Документация и примеры использования
