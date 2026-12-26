//
//  EditCommandCheckTests.swift
//  macSVGTests
//

import XCTest

@MainActor
final class EditCommandCheckTests: XCTestCase {
    private var document: XMLDocument!
    private var check: EditCommandCheck!

    override func setUp() async throws {
        document = try EditCommandTests.document()
        check = EditCommandCheck { [unowned self] in document }
        check.look()
    }

    private func element(_ id: String) throws -> XMLElement {
        try XCTUnwrap(document.elements(withIDs: [id])[id])
    }

    private func apply(_ commands: EditCommand...) throws {
        check.look()
        let list = EditCommandList(commands)
        _ = try list.apply(to: document)
        check.didApply(list)
    }

    func testCommandsAreNotReported() throws {
        try apply(.setAttribute(element: "r", name: "x", value: "5"), .setAttribute(element: "r", name: "new", value: "a", position: 0))
        try apply(.setName(element: "r", name: "circle"))
        try apply(.remove(node: .element("g")))
        try apply(.move(node: .element("ts2"), to: EditPlace(parent: "t", index: 0)))
        try apply(.insert(EditNode(.text("a")), at: EditPlace(parent: "t", index: 0)))
        try apply(.insert(EditNode(.text("b")), at: EditPlace(parent: "t", index: 0)))   // two texts side by side
        check.look()
        XCTAssertEqual(check.problems, [])
    }

    func testOtherChangesAreReportedOnce() throws {
        func expect(_ problem: String, line: UInt = #line, _ change: () throws -> Void) rethrows {
            let count = check.problems.count
            try change()
            check.look()
            check.look()
            XCTAssertEqual(Array(check.problems.dropFirst(count)), ["changed without an edit command: " + problem], line: line)
        }
        let r = try element("r"), g = try element("g"), t = try element("t")
        try expect("attribute x of <rect>: '1' → '9'") { r.attribute(forName: "x")?.stringValue = "9" }
        expect("attribute y of <rect>: '2' → none") { r.removeAttribute(forName: "y") }
        expect("attribute id of <rect id=\"q\">: none → 'q'") {
            r.addAttribute(XMLNode.attribute(withName: "id", stringValue: "q") as! XMLNode)
        }
        expect("order of the attributes of <g>") { g.setAttributesWith(["fill": "red", "macsvgid": "g"]); g.attributes = g.attributes?.sorted { $0.name! < $1.name! } }
        expect("namespace a of <g>: none → 'b'") { g.addNamespace(XMLNode.namespace(withName: "a", stringValue: "b") as! XMLNode) }
        expect("text of text: 'a < b ' → 'c'") { t.child(at: 0)?.stringValue = "c" }
        expect("contents of <g>: <rect id=\"q\"> → nothing") { r.detach() }
        // A text that is split in two looks the same when written, but the places of other nodes are not
        expect("contents of <text>: text <tspan> <tspan> → text text <tspan> <tspan>") {
            t.insertChild(XMLNode.text(withStringValue: "") as! XMLNode, at: 0)
        }
    }

    func testChangeRightBeforeACommand() throws {
        try element("r").attribute(forName: "x")?.stringValue = "9"
        try apply(.setAttribute(element: "r", name: "x", value: "5"))
        XCTAssertEqual(check.problems, ["changed without an edit command: attribute x of <rect>: '1' → '9'"])
    }

    func testAnotherDocument() throws {
        document = try EditCommandTests.document("<svg macsvgid=\"a\"/>")
        check.look()
        try apply(.setAttribute(element: "a", name: "x", value: "5"))
        XCTAssertEqual(check.problems, [])
    }

    func testOffForNormalUse() {
        XCTAssertNil(EditCommandCheck.check { nil })
    }
}
