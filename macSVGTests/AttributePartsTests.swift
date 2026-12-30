//
//  AttributePartsTests.swift
//  macSVGTests
//

import XCTest

final class AttributePartsTests: XCTestCase {
    private func changed(_ name: String, _ old: String?, _ new: String?) -> [String]? {
        AttributeParts.changed(name, from: old, to: new)?.sorted()
    }

    /// `mine` and `theirs` were both made from `old`
    private func merge(_ name: String, _ old: String?, _ mine: String?, _ theirs: String?) -> String? {
        guard let parts = AttributeParts.changed(name, from: old, to: mine) else { return mine }
        return AttributeParts.replacing(parts, of: name, in: theirs, from: mine) ?? mine
    }

    func testPointsOfPaths() {
        XCTAssertEqual(changed("d", "M0 0L10 10L20 20", "M0,0 L10,11 L20,20 "), ["1"])
        XCTAssertEqual(changed("d", "M0 0 10 10 20 20z", "M0,0 L10,10 L20,20 Z"), [], "the same path in another way")
        XCTAssertEqual(changed("d", "m0 0 10 10", "M0,0 l10,10"), [])
        XCTAssertEqual(changed("d", "M0-1.5.5-3e1", "M0,-1.5 L.5,-30"), [])
        XCTAssertEqual(changed("d", "M0 0C1 1 2 2 3 3H5V6S1 2 3 4Q1 2 3 4T5 6", "M0 0C1 1 2 9 3 3H5V7S1 2 3 5Q1 2 3 4T5 6"), ["2", "5", "7"])
        XCTAssertEqual(changed("d", "M0 0a5 5 0 1110 10a5 5 0 0 1 3 3", "M0 0a5 5 0 1 1 10 11a5 6 0 0 1 3 3"), ["2", "3"])
        XCTAssertEqual(changed("d", "M123.4567891 0", "M123.456787,0"), [], "rounded by the point editor")
        XCTAssertEqual(changed("d", "M123.456 0", "M123.457,0"), ["0"])
        XCTAssertEqual(changed("d", "", ""), [])
    }

    func testWhatCannotBeCompared() {
        for (old, new) in [("M0 0L1 1", "M0 0L1 1L2 2"), ("M0 0L1 1", "M0 0l1 1"), ("M0 0L1 1", "M0 0C1 1 2 2 3 3"),
                           ("M0 0", "M0"), ("M0 0", "M0 0 1"), ("M0 0", "L0 0"), ("M0 0", "0 0"), ("M0 0", "M0 0 x"),
                           ("M0 0a1 1 0 2 0 1 1", "M0 0a1 1 0 2 0 1 1"), ("M 0 0 é", "M 0 0 é"), ("M", "M"), ("M0 0", "M0 .")] {
            XCTAssertNil(changed("d", old, new), "\(old) \(new)")
        }
        XCTAssertNil(changed("d", nil, "M0 0"))
        XCTAssertNil(changed("points", "0 0 1", "0 0 1"))
        XCTAssertNil(changed("points", "0 0", "0 0 1 1"))
        XCTAssertNil(changed("x", "1", "2"))
    }

    func testBothChangesStay() {
        XCTAssertEqual(merge("d", "M0 0L10 10L20 20", "M0,0 L11,11 L20,20 ", "M0,0 L10,10 L25,25 Z".replacing(" Z", with: "")), "M0,0 L11,11 L25,25")
        XCTAssertEqual(merge("d", "M0 0 10 10-5-5", "M0,0 L11,11 L-5,-5 ", "M1 1 10 10-5-5"), "M1 1 11,11 -5-5")
        XCTAssertEqual(merge("d", "M0 0h5v5", "M0 0h6v5", "M0 0h5v7"), "M0 0h6v7")
        XCTAssertEqual(merge("points", "0,0 1,1 2,2", "0,0 1,9 2,2", "5,5 1,1 2,2"), "5,5 1,9 2,2")
        XCTAssertEqual(merge("d", "M0 0L1 1", "M0 0L2 2", "M0 0L1 1"), "M0 0L2 2", "nobody else")
        XCTAssertEqual(merge("d", "M0 0L1 1", "M0 0L2 2", "M0 0L3 3"), "M0 0L2 2", "the same point: the later one")
        XCTAssertEqual(merge("d", "M0 0L1 1", "M0 0L2 2", "M0 0L1 1L5 5"), "M0 0L2 2", "a new point in between")
    }

    func testStyles() {
        XCTAssertEqual(changed("style", "fill:red;stroke:blue", "stroke: blue; fill: red;"), [])
        XCTAssertEqual(changed("style", "fill:red;stroke:blue", "FILL:green;opacity:1"), ["fill", "opacity", "stroke"])
        XCTAssertEqual(changed("style", nil, "fill:url(\"a;b\");--X:1"), ["--X", "fill"])
        for text in ["fill:red;fill:blue", "fill", "/* a */fill:red", "a:(;b:1", "a:'b", ":red"] {
            XCTAssertNil(changed("style", text, "fill:red"), text)
        }
        let old = "fill:red; stroke:blue; opacity:1;"
        XCTAssertEqual(merge("style", old, "fill:green; stroke:blue; opacity:1;", "fill:red; stroke:black; opacity:1;"), "fill:green; stroke:black; opacity:1;")
        XCTAssertEqual(merge("style", old, "fill:red; opacity:1;", "fill:pink; stroke:blue; opacity:1;"), "fill:pink; opacity:1;")
        XCTAssertEqual(merge("style", old, old + "x:1;", "fill:pink;"), "fill:pink;x:1;")
        XCTAssertEqual(merge("style", nil, "fill:red", "stroke:blue"), "stroke:blue;fill:red")
        XCTAssertEqual(merge("style", "fill:red", nil, "fill:red;stroke:blue"), "stroke:blue")
        XCTAssertNil(merge("style", "fill:red", nil, "fill:red"))
    }

    /// Any text gives a result, and what was replaced is then the same.
    func testRandomTexts() {
        var random = Generator(state: 7)
        let pieces = ["M", "l", "a", "C", "z", "0", "1", ".5", "-3", " ", ",", "1e3", "é", "+", "h"]
        var compared = 0
        for _ in 0..<20_000 {
            func text() -> String { "M0 0" + (0..<Int.random(in: 0...6, using: &random)).map { _ in pieces.randomElement(using: &random)! }.joined() }
            let old = text(), new = text()
            guard let parts = AttributeParts.changed("d", from: old, to: new) else { continue }
            compared += 1
            let merged = AttributeParts.replacing(parts, of: "d", in: old, from: new) ?? nil
            XCTAssertEqual(AttributeParts.changed("d", from: merged, to: new), [], "\(old) | \(new) | \(merged ?? "nil")")
        }
        XCTAssertGreaterThan(compared, 100)
    }

    func testLongPath() {
        let path = "M0 0" + (1...50_000).map { "L\($0).25 \($0).5" }.joined()
        let start = Date()
        XCTAssertEqual(changed("d", path, path + " "), [])
        XCTAssertLessThan(Date().timeIntervalSince(start), 3)
    }

    // MARK: - Undo

    private func document(_ d: String) throws -> XMLDocument {
        try XMLDocument(xmlString: "<svg macsvgid=\"root\"><path macsvgid=\"p\" d=\"\(d)\"/></svg>")
    }
    private func set(_ d: String) -> EditCommandList { EditCommandList([.setAttribute(element: "p", name: "d", value: d)]) }

    func testUndoLeavesOtherPoints() throws {
        let document = try document("M0 0L1 1L2 2")
        func path() -> String? { document.element(withID: "p", index: nil)?.attributeValue("d") }
        let step = EditUndoStep(inverse: try set("M0 0L5 5L2 2").apply(to: document))
        _ = try set("M0 0L5 5L9 9").apply(to: document)
        XCTAssertNil(step.question(in: document))
        let result = step.takeBack(in: document)
        XCTAssertEqual(result.conflicts, [])
        XCTAssertEqual(path(), "M0 0L1 1L9 9")
        XCTAssertEqual(result.oppositeStep.takeBack(in: document).conflicts, [])
        XCTAssertEqual(path(), "M0 0L5 5L9 9")

        // The same point
        _ = try set("M0 0L6 6L9 9").apply(to: document)
        XCTAssertNotNil(step.question(in: document))
        XCTAssertEqual(step.takeBack(in: document).conflicts.count, 1)
        XCTAssertEqual(path(), "M0 0L6 6L9 9")
        step.answer = .goBack
        XCTAssertEqual(step.takeBack(in: document).conflicts, [])
        XCTAssertEqual(path(), "M0 0L1 1L9 9")
    }

    /// The original text comes back, not only the same points.
    func testUndoRestoresTheText() throws {
        let document = try document("M0 0 1 1")
        let step = EditUndoStep(inverse: try set("M5,5 L6,6 ").apply(to: document))
        _ = try set("M7,7 L8,8 ").apply(to: document)
        step.answer = .goBack
        _ = step.takeBack(in: document)
        XCTAssertEqual(document.element(withID: "p", index: nil)?.attributeValue("d"), "M0 0 1 1")
    }

    /// Someone else moves another point in the middle of a drag.
    func testUndoOfDrag() throws {
        let document = try document("M0 0L1 1L2 2")
        let step = EditUndoStep(inverse: try set("M0 0L3 3L2 2").apply(to: document))
        _ = try set("M0 0L3 3L9 9").apply(to: document)
        step.add(try set("M0 0L4 4L9 9").apply(to: document))
        _ = try set("M7 7L4 4L9 9").apply(to: document)
        XCTAssertEqual(step.takeBack(in: document).conflicts, [])
        XCTAssertEqual(document.element(withID: "p", index: nil)?.attributeValue("d"), "M7 7L1 1L9 9")
    }
}
