import Foundation
import XCTest
@testable import LinkyHubWebhooks

private struct Vectors: Decodable {
    struct Case: Decodable {
        let name, id, timestamp, body, signature: String
        let now: Int64
        let valid: Bool
    }
    let secret: String
    let cases: [Case]
}

final class WebhookTests: XCTestCase {
    private func vectors() throws -> Vectors {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "vectors", withExtension: "json"))
        return try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: url))
    }

    func testSharedVectors() throws {
        let v = try vectors()
        let webhook = try Webhook(secret: v.secret)
        for c in v.cases {
            let now = Date(timeIntervalSince1970: TimeInterval(c.now))
            let result = Result { try webhook.verifyRaw(body: Data(c.body.utf8), id: c.id, timestamp: c.timestamp, signature: c.signature, now: now) }
            if case .success = result { XCTAssertTrue(c.valid, c.name) } else { XCTAssertFalse(c.valid, c.name) }
        }
    }

    func testParsesTheEnvelope() throws {
        let v = try vectors()
        let c = v.cases[1]
        let event = try Webhook(secret: v.secret).verify(
            body: Data(c.body.utf8),
            headers: ["Webhook-Id": c.id, "WEBHOOK-TIMESTAMP": c.timestamp, "webhook-signature": c.signature],
            now: Date(timeIntervalSince1970: TimeInterval(c.now)))
        XCTAssertEqual(event.type, "order.paid")
        XCTAssertEqual(event.creator?.id, "user_1")
        XCTAssertEqual(event.instanceId, "inst_1")
        XCTAssertEqual(event.idempotencyKey, "idem_1")
        XCTAssertEqual(event.timestamp, 1764115200000)
        XCTAssertEqual((event.data as? [String: Any])?["amountCents"] as? Int, 2500)
    }

    func testMissingHeadersAndBadSecret() throws {
        let webhook = try Webhook(secret: try vectors().secret)
        XCTAssertThrowsError(try webhook.verify(body: Data("{}".utf8), headers: [:])) {
            XCTAssertEqual($0 as? WebhookVerificationError, .missingHeaders)
        }
        XCTAssertThrowsError(try Webhook(secret: "whsec_***"))
    }
}
