# Bug: Inline attachments not detected in multipart/related

## SwiftEmailParser version
Local build (latest)

## Description
`EmailMessage.inlineAttachments` returns empty array for a `multipart/related` message containing an inline image with `Content-ID`.

## Expected behavior
`email.inlineAttachments` should contain 1 attachment with `contentId == "logo"`.

## Actual behavior
`email.inlineAttachments` is empty (count == 0), or `contentId` doesn't match `"logo"`.

## Minimal reproducer

```swift
import SwiftEmailParser

let raw = """
From: test@example.com\r
Content-Type: multipart/related;\r
\tboundary="outer"\r
\r
--outer\r
Content-Type: multipart/alternative;\r
\tboundary="inner"\r
\r
--inner\r
Content-Type: text/plain; charset=utf-8\r
Content-Transfer-Encoding: 8bit\r
\r
Plain text body\r
--inner\r
Content-Type: text/html; charset=utf-8\r
Content-Transfer-Encoding: 8bit\r
\r
<html><body>HTML body</body></html>\r
--inner--\r
--outer\r
Content-Type: image/png; name="logo.png"\r
Content-Transfer-Encoding: base64\r
Content-ID: <logo>\r
\r
iVBORw0KGgo=\r
--outer--\r
"""

let email = try EmailMessage(data: Data(raw.utf8))

// Expected: 1
print("inlineAttachments count:", email.inlineAttachments.count)

// Expected: "logo"
print("contentId:", email.inlineAttachments.first?.contentId ?? "nil")

// These work fine:
print("textBody:", email.textBody ?? "nil")
print("htmlBody:", email.htmlBody ?? "nil")
```

## Possible causes
1. `Attachment.isInline` might require `Content-Disposition: inline` explicitly, while this part only has `Content-ID` (common pattern in real emails)
2. `contentId` might retain angle brackets (`<logo>` instead of `logo`)
3. Parts inside `multipart/related` with `Content-ID` but no explicit `Content-Disposition` might not be classified as attachments at all

## Impact
CID-based inline images in HTML emails (`<img src="cid:logo">`) won't be resolved if `inlineAttachments` is empty.
