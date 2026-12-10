# Linky Hub webhooks for Swift

Verifies [Linky Hub](https://linkyhub.net) webhook deliveries in server-side Swift (Vapor, Hummingbird)
or anywhere else. Uses CryptoKit on Apple platforms and swift-crypto on Linux.

Deliveries are signed with [Standard Webhooks](https://www.standardwebhooks.com): headers
`webhook-id`, `webhook-timestamp` and `webhook-signature` (`v1,` + base64 HMAC-SHA256 of
`id.timestamp.body`). This package checks the signature in constant time, refuses timestamps more than
five minutes off, and accepts any of the space-separated signatures sent during a secret rotation.

## Install

```swift
.package(url: "https://github.com/linky-hub/linkyhub-webhooks-swift.git", from: "0.1.0"),
// target dependency:
.product(name: "LinkyHubWebhooks", package: "linkyhub-webhooks-swift"),
```

## Use (Vapor)

Verify the **raw** body, before any decoding:

```swift
import LinkyHubWebhooks
import Vapor

let webhook = try Webhook(secret: Environment.get("LINKYHUB_WEBHOOK_SECRET")!) // whsec_...

app.post("webhooks", "linkyhub") { req -> HTTPStatus in
    let body = Data(buffer: req.body.data ?? ByteBuffer())
    let headers = Dictionary(req.headers.map { ($0.name, $0.value) }, uniquingKeysWith: { a, _ in a })
    do {
        let event = try webhook.verify(body: body, headers: headers)
        // event.id, event.type ("order.paid"), event.creator?.id, event.raw
        return .noContent
    } catch {
        return .badRequest
    }
}
```

`verifyRaw(body:id:timestamp:signature:now:)` checks without parsing.

## The envelope

`WebhookEvent` has `id`, `type`, `timestamp` (epoch ms), `instanceId`, `idempotencyKey`, `creator`,
`data`, `actor` and `raw` (the body, to decode `data` into your own `Decodable` types). `id` equals the
`webhook-id` header and is the same on every retry: use it to skip duplicates. `creator` is `nil` only on
`webhook.test`. Answer `2xx` within a few seconds and do the work afterwards. See the
[webhooks guide](https://linkyhub.net/docs/webhooks).

## Tests

`Tests/LinkyHubWebhooksTests/vectors.json` holds the test vectors shared by every Linky Hub webhooks library.

```bash
swift test
```

## License

MIT
