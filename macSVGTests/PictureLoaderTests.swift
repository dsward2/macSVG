//
//  PictureLoaderTests.swift
//  macSVGTests
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import XCTest

@available(macOS, deprecated: 10.14, message: "Uses the page of a WebView")
@MainActor
final class PictureLoaderTests: XCTestCase {
    private func response(_ status: Int, retryAfter: String? = nil) throws -> HTTPURLResponse {
        let url = try XCTUnwrap(URL(string: "https://example.com/a.png"))
        return try XCTUnwrap(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil,
                                             headerFields: retryAfter.map { ["Retry-After": $0] }))
    }

    func testDelay() throws {
        XCTAssertEqual(PictureLoader.delay(after: try response(429), attempt: 1), 1)
        XCTAssertEqual(PictureLoader.delay(after: try response(429), attempt: 3), 4)
        XCTAssertEqual(PictureLoader.delay(after: try response(429, retryAfter: "1"), attempt: 3), 4)
        XCTAssertEqual(PictureLoader.delay(after: try response(429, retryAfter: " 10 "), attempt: 1), 10)
        XCTAssertEqual(PictureLoader.delay(after: try response(429, retryAfter: "-5"), attempt: 1), 1)
        XCTAssertEqual(PictureLoader.delay(after: try response(429, retryAfter: "nan"), attempt: 1), 1)
        XCTAssertEqual(PictureLoader.delay(after: try response(503, retryAfter: "Fri, 01 Jan 2027 00:00:00 GMT"), attempt: 2), 2)
        XCTAssertNil(PictureLoader.delay(after: try response(429, retryAfter: "3600"), attempt: 1))
    }

    func testOnlyRefusalsForNow() {
        for status in [429, 503] { XCTAssertTrue(PictureLoader.isRefusalForNow(status)) }
        for status in [200, 304, 401, 403, 404, 410] { XCTAssertFalse(PictureLoader.isRefusalForNow(status)) }
    }

    func testRequestKeepsItsParts() throws {
        var request = URLRequest(url: try XCTUnwrap(URL(string: "https://example.com/a.png")))
        request.mainDocumentURL = URL(string: "macsvg-page://one/")
        request.setValue("agent", forHTTPHeaderField: "User-Agent")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let result = PictureLoader.request(for: request)
        XCTAssertEqual(result.cachePolicy, .useProtocolCachePolicy)
        XCTAssertEqual(result.mainDocumentURL, request.mainDocumentURL)
        XCTAssertEqual(result.value(forHTTPHeaderField: "User-Agent"), "agent")

        request.httpMethod = "POST"
        XCTAssertEqual(PictureLoader.request(for: request).cachePolicy, .reloadIgnoringLocalCacheData)
        XCTAssertEqual(PictureLoader.request(for: request).httpMethod, "POST")
        request = URLRequest(url: URL(fileURLWithPath: "/tmp/a.png"))
        XCTAssertEqual(PictureLoader.request(for: request).cachePolicy, .reloadIgnoringLocalCacheData)
    }
}
