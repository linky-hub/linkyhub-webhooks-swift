import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// Why a delivery was refused. Answer 400 and drop it.
public enum WebhookVerificationError: Error, Equatable {
    case invalidSecret
    case missingHeaders
    case invalidTimestamp
    case timestampTooOld
    case timestampTooNew
    case noMatchingSignature
    case invalidPayload(String)
}

/// The envelope of every delivery.
public struct WebhookEvent: Decodable, Sendable {
    public struct Creator: Decodable, Sendable, Equatable {
        public let id: String
    }

    /// Same as the `webhook-id` header, and the same on every retry.
    public let id: String
    /// The event, e.g. `order.paid`.
    public let type: String
    /// Epoch milliseconds.
    public let timestamp: Int64
    public let instanceId: String?
    public let idempotencyKey: String?
    /// `nil` only when no creator is involved, as on `webhook.test`.
    public let creator: Creator?
    /// The raw JSON of the delivery; decode `data` and `actor` into your own types from it.
    public internal(set) var raw: Data = Data()

    enum CodingKeys: String, CodingKey {
        case id, type, timestamp, creator
        case instanceId = "instance_id"
        case idempotencyKey = "idempotency_key"
    }

    /// `data` and `actor` as Foundation objects.
    public var data: Any? { (try? JSONSerialization.jsonObject(with: raw) as? [String: Any])?["data"] }
    public var actor: Any? { (try? JSONSerialization.jsonObject(with: raw) as? [String: Any])?["actor"] }
}

/// Verifies Linky Hub webhook deliveries (Standard Webhooks: webhook-id, webhook-timestamp, webhook-signature).
public struct Webhook: Sendable {
    /// Deliveries older or newer than this are refused.
    public static let tolerance: TimeInterval = 300

    private let key: SymmetricKey

    /// - Parameter secret: the signing secret, `whsec_` followed by base64.
    public init(secret: String) throws {
        let b64 = secret.hasPrefix("whsec_") ? String(secret.dropFirst(6)) : secret
        guard let data = Data(base64Encoded: b64), !data.isEmpty else { throw WebhookVerificationError.invalidSecret }
        key = SymmetricKey(data: data)
    }

    /// Verifies and parses a delivery. `headers` names are matched case-insensitively.
    public func verify(body: Data, headers: [String: String], now: Date = Date()) throws -> WebhookEvent {
        func header(_ name: String) -> String? {
            headers.first { $0.key.lowercased() == name }?.value
        }
        try verifyRaw(body: body, id: header("webhook-id"), timestamp: header("webhook-timestamp"),
                      signature: header("webhook-signature"), now: now)
        do {
            var event = try JSONDecoder().decode(WebhookEvent.self, from: body)
            event.raw = body
            return event
        } catch {
            throw WebhookVerificationError.invalidPayload(String(describing: error))
        }
    }

    /// Checks the signature and timestamp only.
    public func verifyRaw(body: Data, id: String?, timestamp: String?, signature: String?, now: Date = Date()) throws {
        guard let id, let timestamp, let signature, !id.isEmpty, !timestamp.isEmpty, !signature.isEmpty else {
            throw WebhookVerificationError.missingHeaders
        }
        guard let ts = Int64(timestamp.trimmingCharacters(in: .whitespaces)) else {
            throw WebhookVerificationError.invalidTimestamp
        }
        let skew = Int64(now.timeIntervalSince1970) - ts
        if skew > Int64(Self.tolerance) { throw WebhookVerificationError.timestampTooOld }
        if skew < -Int64(Self.tolerance) { throw WebhookVerificationError.timestampTooNew }

        var content = Data("\(id).\(timestamp).".utf8)
        content.append(body)
        // During a secret rotation the header carries several space-separated "v1,<base64>" entries.
        for entry in signature.split(separator: " ") where entry.hasPrefix("v1,") {
            guard let given = Data(base64Encoded: String(entry.dropFirst(3))) else { continue }
            if HMAC<SHA256>.isValidAuthenticationCode(given, authenticating: content, using: key) { return }
        }
        throw WebhookVerificationError.noMatchingSignature
    }
}
