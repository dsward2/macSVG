//
//  DocumentSizeTests.swift
//  macSVGTests
//

import XCTest

@MainActor
final class DocumentSizeTests: XCTestCase {
    private func document(_ text: String) throws -> XMLDocument {
        try XMLDocument(xmlString: text, options: [.nodePreserveCDATA, .nodePreserveWhitespace])
    }

    private func count(_ document: XMLDocument, turns: Int = .max) -> Int {
        let reader = DocumentTextReader(document), counter = ByteCounter()
        while true {
            // a time in the past: as few nodes as possible in each turn
            let isComplete = reader.read(until: turns == .max ? .infinity : 0)
            counter.add(reader.takePieces())
            if isComplete { return counter.count }
        }
    }

    private let mixed = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <!DOCTYPE svg PUBLIC "-//W3C//DTD SVG 1.1//EN" "http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd">
        <!--one--><svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="10">
          <?go a b?><a b="&lt;&gt;&amp;&quot;' é 漢 😀" xlink:href="#x"/><c></c>
          <text>&lt;&gt;&amp;"' é 😀</text><script><![CDATA[a<b&&c]]></script>
        </svg><!--two-->
        """

    func testCountsWhatIsWritten() throws {
        let document = try document(mixed)
        let written = document.xmlString(options: .nodePreserveCDATA)
        XCTAssertEqual(count(document), written.utf8.count, written)
        XCTAssertEqual(count(document, turns: 1), written.utf8.count)
    }

    func testDoesNotCountMacsvgids() throws {
        let document = try document("<svg><g macsvgid=\"abc\"><path macsvgid=\"def\" d=\"M0 0\"/></g></svg>")
        let without = try self.document("<svg><g><path d=\"M0 0\"/></g></svg>")
        XCTAssertEqual(count(document), without.xmlString(options: .nodePreserveCDATA).utf8.count)
    }

    /// What cannot be written at once, and the spaces between elements
    func testLargeDocuments() throws {
        let long = String(repeating: "&amp;&quot;é", count: 30_000)
        let picture = try document("<svg xmlns=\"s\" xmlns:x=\"y\"><image macsvgid=\"1\" x:href=\"\(long)\"/><a/></svg>")
        let pictureLength = picture.xmlString(options: .nodePreserveCDATA).utf8.count - " macsvgid=\"1\"".utf8.count
        XCTAssertEqual(count(picture), pictureLength)

        let group = "\n  <g id=\"g\">\n    <path d=\"M0 0\"/>\n    <path d=\"M1 1\"/>\n  </g>"
        let many = try document("<svg>" + String(repeating: group, count: 500) + "\n</svg>")
        let manyLength = many.xmlString(options: .nodePreserveCDATA).utf8.count
        XCTAssertEqual(count(many), manyLength, accuracy: 2)
        XCTAssertEqual(count(many, turns: 1), count(many))
    }

    func testManyTurnsGiveTheSameCount() throws {
        let document = try document("<svg>" + String(repeating: "<g><path d=\"M0 0\"/>text</g>", count: 500) + "</svg>")
        XCTAssertEqual(count(document, turns: 1), document.xmlString(options: .nodePreserveCDATA).utf8.count)
    }

    func testText() {
        XCTAssertEqual(DocumentSize.text(forByteCount: 0), "1 KB")
        XCTAssertEqual(DocumentSize.text(forByteCount: 1499), "1 KB")
        XCTAssertEqual(DocumentSize.text(forByteCount: 24_300), "24 KB")
        XCTAssertEqual(DocumentSize.text(forByteCount: 1_234_567), 1235.formatted() + " KB")
    }

    func testFollowsChangesAndTellsOnlyAboutAnotherText() throws {
        let document = try document("<svg><a/></svg>")
        var tells = 0
        let size = DocumentSize(document: { document }, didChange: { tells += 1 })
        size.quietTime = 0.05
        XCTAssertNil(size.text)
        size.documentDidChange()
        wait { size.text == "1 KB" }
        size.documentDidChange()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
        XCTAssertEqual(tells, 1)
        document.rootElement()!.setAttributesWith(["d": String(repeating: "x", count: 50_000)])
        size.documentDidChange()
        wait { size.text == "50 KB" }
        XCTAssertEqual(tells, 2)
    }

    func testCountsAlsoIfChangesNeverStop() throws {
        let document = try document("<svg/>")
        let size = DocumentSize(document: { document }, didChange: {})
        size.quietTime = 0.5
        size.longestWait = 0.6
        let end = Date(timeIntervalSinceNow: 2)
        while size.text == nil && Date() < end {
            size.documentDidChange()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
        }
        XCTAssertEqual(size.text, "1 KB")
    }

    func testNothingAfterStop() throws {
        let document = try document("<svg/>")
        let size = DocumentSize(document: { document }, didChange: { XCTFail("the window has closed") })
        size.quietTime = 0.02
        size.documentDidChange()
        size.stop()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
        XCTAssertNil(size.text)
    }

    private func wait(line: UInt = #line, for condition: () -> Bool) {
        let end = Date(timeIntervalSinceNow: 3)
        while !condition() && Date() < end {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
        }
        XCTAssertTrue(condition(), line: line)
    }
}
