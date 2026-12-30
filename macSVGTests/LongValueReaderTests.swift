//
//  LongValueReaderTests.swift
//  macSVGTests
//

import XCTest

final class LongValueReaderTests: XCTestCase {
    private let options: XMLNode.Options = [.nodePreserveCDATA, .nodePreserveWhitespace]

    private func svg(_ content: String) -> String {
        "<?xml version=\"1.0\"?>\n<svg xmlns:xlink=\"http://www.w3.org/1999/xlink\">\n \(content)<g id=\"é\"/></svg>"
    }

    private func base64(_ count: Int) -> String {
        String(String(repeating: "QUJDxyz0+/8a", count: count / 12 + 1).prefix(count))
    }

    private func checkSame(_ xml: String, line: UInt = #line) throws {
        let expected = try XMLDocument(data: Data(xml.utf8), options: options).xmlString(options: .nodePreserveCDATA)
        for forOutline in [false, true] {
            let document = try LongValueReader.document(data: Data(xml.utf8), options: options, forOutline: forOutline)
            XCTAssertEqual(document is OutlineXMLDocument, forOutline, line: line)
            XCTAssertTrue(document.xmlString(options: .nodePreserveCDATA) == expected, "different", line: line)
        }
        let fromString = try LongValueReader.document(xmlString: xml, options: options)
        let expectedFromString = try XMLDocument(xmlString: xml, options: options).xmlString(options: .nodePreserveCDATA)
        XCTAssertTrue(fromString.xmlString(options: .nodePreserveCDATA) == expectedFromString, "different", line: line)
    }

    func testReadsVeryLargePictureQuickly() throws {
        let picture = "data:image/png;base64," + base64(12_000_000)
        let start = Date()
        let document = try LongValueReader.document(data: Data(svg("<image xlink:href=\"\(picture)\"/>").utf8),
                                                    options: options, forOutline: true)
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
        let image = document.rootElement()?.elements(forName: "image").first
        XCTAssertTrue(image?.attribute(forName: "xlink:href")?.stringValue == picture)
    }

    func testOutlineElementsHaveTheirClass() throws {
        let xml = svg("<image xlink:href=\"\(base64(2_500_000))\"/>")
        let document = try LongValueReader.document(data: Data(xml.utf8), options: [], forOutline: true)
        XCTAssertTrue(document.rootElement()?.elements(forName: "image").first is OutlineXMLElement)
    }

    func testSameAsOrdinaryReader() throws {
        try checkSame(svg("<image xlink:href='data:image/png;base64,\(base64(2_500_000))' id=\"a\"/><rect x=\"1\"/>"))
    }

    func testSameWithLineEnds() throws {
        for lineEnd in ["\n", "\r\n", "\r", "\t "] {
            let lines = String(repeating: base64(76) + lineEnd, count: 30_000)
            try checkSame(svg("<image xlink:href=\"data:image/png;base64,\(lineEnd)\(lines)\"/>"))
        }
    }

    func testSameWithSeveralRuns() throws {
        let run = base64(1_100_000)
        try checkSame(svg("<image a=\"\(run)\" b=\"\(run)#\(run)\"/>"))
    }

    func testSameInTextCDATAAndComments() throws {
        let run = base64(2_500_000)
        try checkSame(svg("<style>\(run)</style>"))
        try checkSame(svg("<style><![CDATA[\(run)\n]]></style>"))
        try checkSame(svg("<!--\(run)-->"))
        try checkSame(svg("<image a=\"\(run)\"/><text>\(run)</text>"))
    }

    func testElement() throws {
        let xml = "<image href=\"data:image/png;base64,\(base64(2_500_000))\"/>"
        XCTAssertTrue(try LongValueReader.element(xmlString: xml).xmlString == XMLElement(xmlString: xml).xmlString)
    }

    func testWrongXMLStillFails() {
        XCTAssertThrowsError(try LongValueReader.document(data: Data("<svg a=\"\(base64(2_500_000))\"".utf8), options: options, forOutline: false))
    }
}
