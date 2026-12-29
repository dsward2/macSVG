//
//  EditCommandTests.swift
//  macSVGTests
//

import XCTest

final class EditCommandTests: XCTestCase {
    static let sample = """
    <?xml version="1.0"?><!--before--><svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" \
    width="100" macsvgid="root" height="80"><!--note--><g macsvgid="g" fill="red">\n  <rect macsvgid="r" x="1" y="2"/>\n</g>\
    <text macsvgid="t">a &lt; b <tspan macsvgid="ts">&amp;</tspan> <tspan macsvgid="ts2">é</tspan></text>\
    <image macsvgid="i" xlink:href="a.png"/><script macsvgid="s"><![CDATA[ if (a < b && c) {} ]]></script></svg>
    """

    static func document(_ text: String = sample) throws -> XMLDocument {
        try OutlineXMLDocument(xmlString: text, options: [.nodePreserveCDATA, .nodePreserveWhitespace])
    }

    static func text(_ document: XMLDocument) -> String {
        document.xmlString(options: .nodePreserveCDATA)
    }

    /// Applies the command and checks the result: `old` must have become `new`, and nothing else changed.
    /// Then checks that the inverse, and the inverse of that, work too, also after being sent as messages.
    private func check(_ command: EditCommand, _ old: String, _ new: String, line: UInt = #line) throws {
        let document = try Self.document()
        let before = Self.text(document)
        XCTAssertEqual(before.components(separatedBy: old).count, 2, "\(old) must be there once", line: line)
        let after = before.replacingOccurrences(of: old, with: new)

        let inverse = try sent(command).apply(to: document)
        XCTAssertEqual(Self.text(document), after, line: line)
        let again = try sent(inverse).apply(to: document)
        XCTAssertEqual(Self.text(document), before, "undo", line: line)
        _ = try sent(again).apply(to: document)
        XCTAssertEqual(Self.text(document), after, "redo", line: line)
    }

    private func sent(_ command: EditCommand) throws -> EditCommand {
        let received = try JSONDecoder().decode(EditCommand.self, from: JSONEncoder().encode(command))
        XCTAssertEqual(received, command)
        return received
    }

    private func checkError(_ command: EditCommand, _ expected: EditCommandError, line: UInt = #line) throws {
        let document = try Self.document()
        let before = Self.text(document)
        XCTAssertThrowsError(try command.apply(to: document), line: line) { error in
            XCTAssertEqual(error as? EditCommandError, expected, line: line)
        }
        XCTAssertEqual(Self.text(document), before, "an error must not change the document", line: line)
    }

    /// The outline finds its rows by hash and equality, which must not depend on the contents
    func testElementsAreEqualOnlyToThemselves() throws {
        let document = try OutlineXMLDocument(xmlString: "<svg macsvgid=\"a\"><g/><g/></svg>", options: .nodePreserveCDATA)
        _ = try EditCommand.insert(Self.group("b", [Self.rect("c"), Self.rect("d")]), at: EditPlace(parent: "a", index: 0)).apply(to: document)
        let copy = try XCTUnwrap(document.copy() as? XMLDocument)
        XCTAssertEqual(Self.text(copy), Self.text(document))
        for root in [document.rootElement(), copy.rootElement()] {
            let elements = try XCTUnwrap(root?.nodes(forXPath: "descendant-or-self::*"))
            XCTAssertEqual(elements.count, 6)
            XCTAssertEqual(Set(elements).count, 6)
            XCTAssertTrue(elements.allSatisfy { $0 is OutlineXMLElement })
        }
        let element = try XCTUnwrap(document.rootElement())
        let hash = element.hash
        element.addAttribute(XMLNode.attribute(withName: "x", stringValue: "1") as! XMLNode)
        XCTAssertEqual(element.hash, hash)
    }

    static func rect(_ id: String?) -> EditNode {
        EditNode(.element(name: "rect", namespaces: [], attributes: id.map { [EditAttribute(name: "macsvgid", value: $0)] } ?? [], children: []))
    }

    static func group(_ id: String, _ children: [EditNode]) -> EditNode {
        EditNode(.element(name: "g", namespaces: [], attributes: [EditAttribute(name: "macsvgid", value: id)], children: children))
    }

    // MARK: - each command

    func testSetAttribute() throws {
        try check(.setAttribute(element: "r", name: "x", value: "9"), #"x="1""#, #"x="9""#)
        try check(.setAttribute(element: "r", name: "rx", value: #"<"&'é"#), #"y="2""#, #"y="2" rx="&lt;&quot;&amp;'é""#)
        try check(.setAttribute(element: "r", name: "rx", value: "3", position: 1), #"x="1""#, #"rx="3" x="1""#)
        try check(.setAttribute(element: "i", name: "xlink:href", value: "b.png"), "a.png", "b.png")
        try check(.setAttribute(element: "r", name: "x", value: ""), #"x="1""#, #"x="""#)
    }

    func testRemoveAttribute() throws {
        // it must come back in the same place
        try check(.setAttribute(element: "root", name: "width", value: nil), #" width="100""#, "")
        try check(.setAttribute(element: "r", name: "x", value: nil), #" x="1""#, "")
        try check(.setAttribute(element: "i", name: "xlink:href", value: nil), #" xlink:href="a.png""#, "")
        try check(.setAttribute(element: "r", name: "none", value: nil), #"x="1""#, #"x="1""#)
    }

    func testNamespaces() throws {
        try check(.setAttribute(element: "root", name: "xmlns:a", value: "urn:a"), #"1999/xlink""#, #"1999/xlink" xmlns:a="urn:a""#)
        try check(.setAttribute(element: "root", name: "xmlns", value: "urn:b"), "http://www.w3.org/2000/svg", "urn:b")
        try check(.setAttribute(element: "root", name: "xmlns", value: nil), #" xmlns="http://www.w3.org/2000/svg""#, "")
    }

    func testSetText() throws {
        try check(.setText(node: .child(EditPlace(parent: "t", index: 0)), text: "<&>\n"), "a &lt; b ", "&lt;&amp;&gt;\n")
        try check(.setText(node: .child(EditPlace(parent: "s", index: 0)), text: "a < 1 && 2"), " if (a < b && c) {} ", "a < 1 && 2")
        try check(.setText(node: .child(EditPlace(parent: "root", index: 0)), text: "new"), "note", "new")
        try check(.setText(node: .child(EditPlace(parent: nil, index: 0)), text: "top"), "before", "top")
    }

    func testInsert() throws {
        try check(.insert(Self.rect("new"), at: EditPlace(parent: "g", index: 0)), #"fill="red">"#, #"fill="red"><rect macsvgid="new"></rect>"#)
        try check(.insert(EditNode(.text("x < y")), at: EditPlace(parent: "ts", index: 1)), "&amp;</tspan>", "&amp;x &lt; y</tspan>")
        try check(.insert(EditNode(.cdata("x < y")), at: EditPlace(parent: "g", index: 1)), "\n</g>", "<![CDATA[x < y]]>\n</g>")
        try check(.insert(EditNode(.comment("c")), at: EditPlace(parent: nil, index: 0)), "<!--before-->", "<!--c--><!--before-->")
        try check(.insert(EditNode(.processingInstruction(name: "p", text: "q")), at: EditPlace(parent: "root", index: 1)), "<!--note-->", "<!--note--><?p q?>")

        let use = EditNode(.element(name: "g", namespaces: [EditAttribute(name: "a", value: "urn:a")],
            attributes: [EditAttribute(name: "macsvgid", value: "n1"), EditAttribute(name: "a:b", value: "1")],
            children: [EditNode(.text("\n")), EditNode(.element(name: "use", namespaces: [], attributes: [
                EditAttribute(name: "xlink:href", value: "#r"), EditAttribute(name: "macsvgid", value: "n2")], children: []))]))
        try check(.insert(use, at: EditPlace(parent: "root", index: 4)), "<script",
            ##"<g xmlns:a="urn:a" macsvgid="n1" a:b="1">\##n<use xlink:href="#r" macsvgid="n2"></use></g><script"##)
    }

    func testRemove() throws {
        try check(.remove(node: .element("g")), "<g macsvgid=\"g\" fill=\"red\">\n  <rect macsvgid=\"r\" x=\"1\" y=\"2\"></rect>\n</g>", "")
        try check(.remove(node: .element("s")), #"<script macsvgid="s"><![CDATA[ if (a < b && c) {} ]]></script>"#, "")
        try check(.remove(node: .element("i")), #"<image macsvgid="i" xlink:href="a.png"></image>"#, "")
        try check(.remove(node: .child(EditPlace(parent: "root", index: 0))), "<!--note-->", "")
        try check(.remove(node: .child(EditPlace(parent: "t", index: 2))), "</tspan> <tspan macsvgid=\"ts2\">é</tspan>", "</tspan>")
        try check(.remove(node: .child(EditPlace(parent: nil, index: 0))), "<!--before-->", "")
    }

    func testMove() throws {
        let rect = #"<rect macsvgid="r" x="1" y="2"></rect>"#
        // its line break goes with it
        try check(.move(node: .element("r"), to: EditPlace(parent: "root", index: 1)),
            #"<g macsvgid="g" fill="red">"# + "\n  " + rect + "\n</g>", "\n  " + rect + #"<g macsvgid="g" fill="red">"# + "\n</g>")
        try check(.move(node: .element("ts2"), to: EditPlace(parent: "ts", index: 0)),
            #"&amp;</tspan> <tspan macsvgid="ts2">é</tspan>"#, #" <tspan macsvgid="ts2">é</tspan>&amp;</tspan>"#)
        try check(.move(node: .child(EditPlace(parent: "root", index: 0)), to: EditPlace(parent: nil, index: 2)),
            #"<!--note--><g macsvgid="g" fill="red">"#, #"<g macsvgid="g" fill="red">"#, alsoAtEnd: "<!--note-->")
    }

    /// For a node that goes from the place of `old` to the end of the document.
    private func check(_ command: EditCommand, _ old: String, _ new: String, alsoAtEnd end: String) throws {
        let document = try Self.document()
        let before = Self.text(document)
        let inverse = try command.apply(to: document)
        XCTAssertEqual(Self.text(document), before.replacingOccurrences(of: old, with: new) + end)
        _ = try inverse.apply(to: document)
        XCTAssertEqual(Self.text(document), before)
    }

    // MARK: - commands that cannot be used

    func testErrors() throws {
        let end = EditPlace(parent: "g", index: 1)
        try checkError(.setAttribute(element: "none", name: "x", value: "1"), .noSuchNode)
        try checkError(.setAttribute(element: "r", name: "a b", value: "1"), .invalidName("a b"))
        try checkError(.setAttribute(element: "r", name: "", value: "1"), .invalidName(""))
        try checkError(.setAttribute(element: "r", name: "macsvgid", value: "1"), .identifierCannotChange)
        try checkError(.setText(node: .element("g"), text: "a"), .elementHasNoText)
        try checkError(.setText(node: .child(EditPlace(parent: "g", index: 1)), text: "a"), .noSuchNode)
        try checkError(.insert(Self.rect("new"), at: EditPlace(parent: "g", index: 2)), .noSuchPlace)
        try checkError(.insert(Self.rect("new"), at: EditPlace(parent: "g", index: -1)), .noSuchPlace)
        try checkError(.insert(Self.rect("new"), at: EditPlace(parent: "none", index: 0)), .noSuchPlace)
        try checkError(.insert(Self.rect("new"), at: EditPlace(parent: nil, index: 0)), .notAllowedAtTopLevel)
        try checkError(.insert(EditNode(.text("a")), at: EditPlace(parent: nil, index: 0)), .notAllowedAtTopLevel)
        try checkError(.insert(Self.rect(nil), at: end), .missingIdentifier)
        try checkError(.insert(Self.rect("r"), at: end), .identifierInUse("r"))
        try checkError(.insert(Self.group("n", [Self.rect("n")]), at: end), .identifierInUse("n"))
        try checkError(.insert(EditNode(.element(name: "a<b", namespaces: [], attributes: [], children: [])), at: end), .invalidName("a<b"))
        try checkError(.remove(node: .element("root")), .notAllowedAtTopLevel)
        try checkError(.move(node: .element("g"), to: EditPlace(parent: "r", index: 0)), .cannotMoveIntoItself)
        try checkError(.move(node: .element("g"), to: EditPlace(parent: "g", index: 0)), .cannotMoveIntoItself)
        try checkError(.move(node: .element("root"), to: EditPlace(parent: "g", index: 0)), .cannotMoveIntoItself)
        try checkError(.move(node: .element("g"), to: EditPlace(parent: nil, index: 0)), .notAllowedAtTopLevel)
        try checkError(.move(node: .element("r"), to: EditPlace(parent: "g", index: 1)), .noSuchPlace)
    }

    func testTextThatIsNotXML() throws {
        let end = EditPlace(parent: "g", index: 1)
        let note = EditNodeReference.child(EditPlace(parent: "root", index: 0))
        try checkError(.setAttribute(element: "r", name: "x", value: "a\u{1}"), .invalidText)
        try checkError(.setText(node: note, text: "a--b"), .invalidText)
        try checkError(.setText(node: note, text: "a-"), .invalidText)
        try checkError(.insert(EditNode(.text("\0")), at: end), .invalidText)
        try checkError(.insert(EditNode(.comment("--><script/>")), at: end), .invalidText)
        try checkError(.insert(EditNode(.processingInstruction(name: "p", text: "?><script/>")), at: end), .invalidText)
        try checkError(.insert(EditNode(.comment("a"), spaceBefore: "<script/>"), at: end), .invalidText)
        try checkError(.insert(EditNode(.text("a"), spaceBefore: " "), at: end), .invalidText)
        try check(.setText(node: .child(EditPlace(parent: "s", index: 0)), text: "a]]>b"), " if (a < b && c) {} ", "a]]]]><![CDATA[>b")
    }

    /// `XMLNode` hides the white space between nodes, so it is easily lost.
    func testHiddenSpace() throws {
        let text = "<svg macsvgid=\"a\">\n\t<g macsvgid=\"b\">\n\t\t<!--c-->\n\t\t<?p q?>\n <r macsvgid=\"c\">  </r>x \n</g>\n</svg>"
        let document = try Self.document(text)
        let before = Self.text(document)
        XCTAssertTrue(before.hasSuffix(text))
        let inverse = try EditCommand.remove(node: .element("b")).apply(to: document)
        XCTAssertTrue(Self.text(document).hasSuffix("<svg macsvgid=\"a\">\n</svg>"))
        _ = try sent(inverse).apply(to: document)
        XCTAssertEqual(Self.text(document), before)
        for reference in [EditNodeReference.element("c"), .child(EditPlace(parent: "b", index: 0)), .child(EditPlace(parent: "b", index: 1))] {
            _ = try sent(try EditCommand.remove(node: reference).apply(to: document)).apply(to: document)
            XCTAssertEqual(Self.text(document), before)
        }
    }

    func testListOfCommands() throws {
        let document = try Self.document()
        let before = Self.text(document)
        let commands: [EditCommand] = [
            .insert(Self.rect("new"), at: EditPlace(parent: "root", index: 0)),
            .setAttribute(element: "new", name: "width", value: "5"),
            .remove(node: .element("g")),
        ]
        let inverses = try EditCommand.apply(commands, to: document).map(\.command)
        XCTAssertNotEqual(Self.text(document), before)
        _ = try EditCommand.apply(inverses, to: document)
        XCTAssertEqual(Self.text(document), before)

        XCTAssertThrowsError(try EditCommand.apply(commands + [.remove(node: .element("g"))], to: document))
        XCTAssertEqual(Self.text(document), before, "all or nothing")
    }

    func testCommandListForObjectiveC() throws {
        let list = EditCommandList([
            .setAttribute(element: "r", name: "x", value: "5"), .setAttribute(element: "g", name: "fill", value: nil),
            .setAttribute(element: "r", name: "y", value: "6"),
        ])
        let received = try EditCommandList(message: list.message())
        XCTAssertEqual(received.commands, list.commands)
        XCTAssertEqual(received.changedAttributes, ["r": ["x", "y"], "g": ["fill"]])
        XCTAssertNil(EditCommandList(list.commands + [.remove(node: .element("r"))]).changedAttributes)

        let document = try Self.document()
        let before = Self.text(document)
        let inverse = try received.apply(to: document)
        XCTAssertNotEqual(Self.text(document), before)
        _ = try inverse.apply(to: document)
        XCTAssertEqual(Self.text(document), before)
        XCTAssertThrowsError(try EditCommandList(message: Data("[{}]".utf8)))
    }

    func testCommandsForOneAttribute() throws {
        let document = try Self.document()
        let before = Self.text(document)
        let element = try XCTUnwrap(try document.nodes(forXPath: "//*[@macsvgid='r']").first as? XMLElement)
        let names = (element.attributes ?? []).map { $0.name ?? "" }

        let change = EditCommandList(element: element, attribute: "x", value: "7")
        XCTAssertEqual(change.commands, [.setAttribute(element: "r", name: "x", value: "7")])
        XCTAssertEqual(EditCommandList(element: element, attribute: "x", value: nil).commands, [.setAttribute(element: "r", name: "x", value: nil)])

        // The new name takes the place and the value of the old one
        let value = element.attribute(forName: "x")?.stringValue
        let inverse = try EditCommandList(element: element, renameAttribute: "x", to: "cx").apply(to: document)
        XCTAssertEqual((element.attributes ?? []).map { $0.name ?? "" }, names.map { $0 == "x" ? "cx" : $0 })
        XCTAssertEqual(element.attribute(forName: "cx")?.stringValue, value)
        _ = try inverse.apply(to: document)
        XCTAssertEqual(Self.text(document), before)

        // A name that is not possible changes nothing
        for name in ["", "a b", "1x", "macsvgid"] {
            XCTAssertThrowsError(try EditCommandList(element: element, renameAttribute: "x", to: name).apply(to: document))
            XCTAssertEqual(Self.text(document), before)
        }
        element.removeAttribute(forName: "macsvgid")
        XCTAssertThrowsError(try change.apply(to: document))
    }

    func testManyElements() throws {
        let document = try Self.document()
        let before = Self.text(document)
        let elements = try document.nodes(forXPath: "//*").compactMap { $0 as? XMLElement }
        let lists = elements.map { EditCommandList(element: $0, attribute: "opacity", value: "0.5") }
        let list = EditCommandList(lists: lists)
        XCTAssertEqual(list.commands, lists.flatMap(\.commands))
        let found = list.changedElements(in: document)
        XCTAssertEqual(found.count, elements.count)
        for element in elements {
            XCTAssertTrue(found[try XCTUnwrap(element.attribute(forName: "macsvgid")?.stringValue)] === element)
        }
        let inverse = try list.apply(to: document)
        XCTAssertTrue(elements.allSatisfy { $0.attribute(forName: "opacity")?.stringValue == "0.5" })
        _ = try inverse.apply(to: document)
        XCTAssertEqual(Self.text(document), before)

        // One element that is not there: nothing changes
        let wrong = EditCommandList(list.commands + [.setAttribute(element: "none", name: "x", value: "1")])
        XCTAssertThrowsError(try wrong.apply(to: document))
        XCTAssertEqual(Self.text(document), before)
        XCTAssertTrue(EditCommandList([.remove(node: .element("r"))]).changedElements(in: document).isEmpty)
    }

    func testNewElement() throws {
        let document = try Self.document()
        let before = Self.text(document)
        let root = try XCTUnwrap(document.rootElement())
        let element = try XMLElement(xmlString: "<text macsvgid=\"n\" x=\"1px\" style=\"a:b;\">Text &lt;1&gt;</text>")
        let list = try EditCommandList(newElement: element, parent: root, index: 1)
        XCTAssertEqual(list.addedElements, ["n"])
        XCTAssertNil(list.changedAttributes)
        XCTAssertNil(EditCommandList(list.commands + [.remove(node: .element("r"))]).addedElements)

        let changes = try XCTUnwrap(EditCommandList(list.commands + [.remove(node: .element("r"))]).pageChanges)
        XCTAssertEqual(changes.added, ["n"])
        XCTAssertEqual(changes.removed, ["r"])
        // Added and removed again: the page never had it
        let nothing = try XCTUnwrap(EditCommandList(list.commands + [.remove(node: .element("n"))]).pageChanges)
        XCTAssertTrue(nothing.added.isEmpty && nothing.removed.isEmpty)

        let place = EditPlace(parent: "n", index: 0)
        func moves(_ commands: EditCommand...) -> [Set<String>]? {
            EditCommandList(commands).pageChanges.map { [$0.removed, $0.added] }
        }
        XCTAssertEqual(moves(.move(node: .element("r"), to: place), .move(node: .element("r"), to: place)), [["r"], ["r"]])
        XCTAssertEqual(moves(.move(node: .element("r"), to: place), .remove(node: .element("r"))), [["r"], []])
        XCTAssertEqual(moves(list.commands[0], .move(node: .element("n"), to: place)), [[], ["n"]])
        XCTAssertEqual(moves(.setName(element: "r", name: "g")), [["r"], ["r"]])

        let texts = EditCommandList([.setText(node: .child(place), text: "a"), .remove(node: .child(EditPlace(parent: "t", index: 0))),
                                     .setAttribute(element: "r", name: "x", value: "1"), .setAttribute(element: "r", name: "y", value: nil)]).pageChanges
        XCTAssertEqual(texts?.texts, ["n", "t"])
        XCTAssertEqual(texts?.attributes, ["r": ["x", "y"]])
        // Outside the root element
        XCTAssertNil(moves(.setText(node: .child(EditPlace(parent: nil, index: 0)), text: "a")))
        XCTAssertNil(moves(.insert(EditNode(.processingInstruction(name: "a", text: "b")), at: place)))
        let inverse = try list.apply(to: document)
        XCTAssertNil(element.parent)
        XCTAssertEqual(root.child(at: 1)?.xmlString, element.xmlString)
        _ = try inverse.apply(to: document)
        XCTAssertEqual(Self.text(document), before)
        // An element without a macsvgid cannot be added
        XCTAssertThrowsError(try EditCommandList(newElement: XMLElement(name: "g"), parent: root, index: 0).apply(to: document))
    }

    // MARK: - outline

    /// Applies the commands to the document, and checks that Undo and Redo give exactly the same nodes.
    private func apply(_ list: EditCommandList, to document: XMLDocument, line: UInt = #line) throws {
        let before = try EditCommandTests.nodes(document)
        let inverse = try EditCommandList(message: list.message()).apply(to: document)
        let after = try EditCommandTests.nodes(document)
        let again = try inverse.apply(to: document)
        XCTAssertEqual(try EditCommandTests.nodes(document), before, "undo", line: line)
        _ = try again.apply(to: document)
        XCTAssertEqual(try EditCommandTests.nodes(document), after, "redo", line: line)
    }

    private static func nodes(_ document: XMLDocument) throws -> [EditNode] {
        try (document.children ?? []).map { try EditNode($0) }
    }

    private static func element(_ id: String, in document: XMLDocument) throws -> XMLElement {
        try XCTUnwrap(document.elements(withIDs: [id])[id])
    }

    private static func ids(_ element: XMLElement) -> [String] {
        (element.children ?? []).map { ($0 as? XMLElement)?.identifier ?? "-" }
    }

    func testSetName() throws {
        try check(.setName(element: "i", name: "use"), "<image macsvgid=\"i\" xlink:href=\"a.png\"></image>", "<use macsvgid=\"i\" xlink:href=\"a.png\"></use>")
        try checkError(.setName(element: "i", name: "a b"), .invalidName("a b"))
        try checkError(.setName(element: "none", name: "g"), .noSuchNode)
    }

    func testRemovedNodes() throws {
        let document = try Self.document("""
        <svg macsvgid="0">a<g macsvgid="1"><g macsvgid="2"/></g>b<!--c-->d<g macsvgid="3">e<g macsvgid="4"/><![CDATA[f]]><g macsvgid="5"/>g<g macsvgid="6"/>h</g>i</svg>
        """)
        let root = try XCTUnwrap(document.rootElement())
        let elements = try ["4", "1", "2", "6", "5"].map { try Self.element($0, in: document) }
        // 2 is in 1; "a" and "b" become one text, CDATA does not
        try apply(EditCommandList(removedNodes: elements), to: document)
        XCTAssertEqual(root.xmlString(options: .nodePreserveCDATA),
            "<svg macsvgid=\"0\">ab<!--c-->d<g macsvgid=\"3\">e<![CDATA[f]]>gh</g>i</svg>")
        XCTAssertEqual(root.childCount, 5)
        XCTAssertEqual(root.child(at: 3)?.childCount, 3)

        // Texts, together with what is between them
        let nodes = [2, 3, 0].map { root.child(at: $0)! }
        try apply(EditCommandList(removedNodes: nodes), to: document)
        XCTAssertEqual(root.xmlString, "<svg macsvgid=\"0\"><!--c-->i</svg>")
        XCTAssertEqual(root.childCount, 2)
        XCTAssertThrowsError(try EditCommandList(removedNodes: [root]).apply(to: document))
    }

    func testMovedElements() throws {
        // Compares with a simple model for all places
        let ids = ["a", "b", "c", "d"]
        for picked in [["b"], ["a", "b"], ["b", "d"], ["d", "a"], ["x"], ["x", "c"], ["c", "x", "y"], ids] {
            for index in 0...4 {
                let document = try Self.document("""
                <svg macsvgid="0">\(ids.map { "<g macsvgid='\($0)'/>" }.joined())<g macsvgid="p"><g macsvgid="x"><g macsvgid="y"/></g></g></svg>
                """)
                let root = try XCTUnwrap(document.rootElement())
                let list = EditCommandList(movedElements: try picked.map { try Self.element($0, in: document) }, to: root, index: index)
                let old = Self.ids(root)
                let moved = picked.filter { $0 != "y" }
                var expected = old.filter { !moved.contains($0) }
                let next = old[index...].first { !moved.contains($0) }
                expected.insert(contentsOf: moved, at: next.flatMap(expected.firstIndex) ?? expected.count)
                try apply(list, to: document)
                XCTAssertEqual(Self.ids(root), expected, "\(picked) to \(index)")
                XCTAssertEqual(list.isEmpty, old == expected, "\(picked) to \(index)")
            }
        }
        let document = try Self.document()
        let g = try Self.element("g", in: document)
        XCTAssertThrowsError(try EditCommandList(movedElements: [g], to: Self.element("r", in: document), index: 0).apply(to: document))
    }

    func testNewElements() throws {
        let document = try Self.document()
        let root = try XCTUnwrap(document.rootElement())
        let old = Self.ids(root)
        let new = try ["n1", "n2"].map { try XMLElement(xmlString: "<g macsvgid='\($0)'/>") }
        try apply(EditCommandList(newElements: new, parent: root, index: 2), to: document)
        XCTAssertEqual(Self.ids(root), Array(old[..<2]) + ["n1", "n2"] + old[2...])

        // Around elements that have different parents. "ts" is in "t".
        let group = try XMLElement(xmlString: "<g macsvgid='n3'/>")
        let elements = try ["r", "t", "ts"].map { try Self.element($0, in: document) }
        try apply(EditCommandList(newElement: group, parent: root, index: 1, enclosing: elements), to: document)
        XCTAssertEqual(Self.ids(try Self.element("n3", in: document)), ["r", "t"])
        XCTAssertEqual(Self.ids(root), ["-", "n3", "g", "n1", "n2", "i", "s"])
        XCTAssertTrue(try Self.element("ts", in: document).parent === elements[1])
    }

    func testCopiedDocument() throws {
        let document = try Self.document()
        let root = try XCTUnwrap(document.rootElement())
        let copy = try XCTUnwrap((document.copy() as? XMLDocument)?.rootElement())
        XCTAssertEqual(copy.xmlString, root.xmlString)
        XCTAssertTrue(try EditCommandList(element: root, shownAs: nil, changedTo: copy).isEmpty)
    }

    func testReplacedElement() throws {
        let document = try Self.document()
        let old = try Self.element("ts2", in: document)
        let text = try Self.element("t", in: document).xmlString
        try apply(EditCommandList(element: old, replacedWith: XMLElement(xmlString: "<a macsvgid=\"new\"/>")), to: document)
        // Also keeps the hidden space before it
        XCTAssertEqual(try Self.element("t", in: document).xmlString,
                       text.replacingOccurrences(of: "<tspan macsvgid=\"ts2\">é</tspan>", with: "<a macsvgid=\"new\"></a>"))
    }

    func testChangedElement() throws {
        func change(_ id: String, _ old: [String], _ new: [String], commands: Int? = nil, line: UInt = #line) throws {
            let document = try Self.document()
            let element = try Self.element(id, in: document)
            var text = element.xmlString(options: .nodePreserveCDATA)
            for (old, new) in zip(old, new) {
                XCTAssertEqual(text.components(separatedBy: old).count, 2, old, line: line)
                text = text.replacingOccurrences(of: old, with: new)
            }
            if id != "0", !text.contains("xmlns:xlink") { text = text.replacingOccurrences(of: "xlink:", with: "") }
            // As in the sheet of the outline: without hidden white space
            let parsed = try XCTUnwrap(try XMLDocument(xmlString: text, options: .nodePreserveCDATA).rootElement())
            let list = try EditCommandList(element: element, shownAs: nil, changedTo: parsed)
            if let commands { XCTAssertEqual(list.commands.count, commands, "\(list.commands)", line: line) }
            try apply(list, to: document)
            func plain(_ element: XMLElement) throws -> String {
                try XCTUnwrap(XMLDocument(xmlString: element.xmlString(options: .nodePreserveCDATA), options: .nodePreserveCDATA).rootElement())
                    .xmlString(options: .nodePreserveCDATA)
            }
            let changed = try Self.element(id, in: document)
            XCTAssertTrue(changed === element, line: line)
            XCTAssertEqual(try plain(changed), try plain(parsed), line: line)
        }
        try change("t", [], [], commands: 0)
        try change("root", [], [], commands: 0)
        try change("root", ["x=\"1\""], ["x=\"5\""], commands: 1)
        try change("root", ["é"], ["è"], commands: 2)
        try change("root", ["width=\"100\" ", "x=\"1\" y=\"2\""], ["class=\"c\" ", "y=\"2\" z=\"0\" x=\"1\""])
        try change("root", ["width=\"100\" macsvgid=\"root\" height=\"80\""], ["height=\"80\" a=\"b\" macsvgid=\"root\" width=\"7\""])
        try change("root", ["xmlns:xlink=\"http://www.w3.org/1999/xlink\""], ["xmlns:q=\"q\" xmlns:xlink=\"http://www.w3.org/1999/xlink\""])
        try change("g", ["<g ", "</g>"], ["<a ", "</a>"], commands: 1)
        try change("root", ["<!--note-->", "<![CDATA[ if (a < b && c) {} ]]>"], ["", "<!--x--><![CDATA[ 1 ]]> 2"])
        // The rect goes into another element, and back to an earlier one
        try change("root", ["<rect macsvgid=\"r\" x=\"1\" y=\"2\"></rect>", "</tspan></text>"], ["", "</tspan><rect macsvgid=\"r\"/></text>"])
        try change("root", ["<tspan macsvgid=\"ts2\">é</tspan>", "<rect "], ["", "<tspan macsvgid=\"ts2\"/><rect "])

        // What is between two changes stays
        try change("root", ["x=\"1\"", "</svg>"], ["x=\"5\"", "<rect macsvgid=\"new\"/></svg>"], commands: 2)

        // The space between the <tspan> elements is hidden. It stays when something else in the text changes.
        let document = try Self.document()
        let element = try Self.element("t", in: document)
        let parsed = try XMLElement(xmlString: element.xmlString.replacingOccurrences(of: "é", with: "e"))
        try apply(EditCommandList(element: element, shownAs: nil, changedTo: parsed), to: document)
        XCTAssertTrue(element.xmlString.contains("</tspan> <tspan macsvgid=\"ts2\">e</tspan>"))
        XCTAssertThrowsError(try EditCommandList(element: element, shownAs: nil, changedTo: XMLElement(xmlString: "<text macsvgid='x'/>")))

        // What the sheet shows has line breaks in the texts. Only the text that was edited changes.
        let mixed = try Self.document("<svg macsvgid=\"0\"><text macsvgid=\"1\">a<tspan macsvgid=\"2\"/> <tspan macsvgid=\"3\"/> b<tspan macsvgid=\"4\"/>c</text></svg>")
        let root = try XCTUnwrap(mixed.rootElement())
        let shown = root.xmlString(options: .nodePrettyPrint)
        XCTAssertNotEqual(try XMLElement(xmlString: shown).xmlString, root.xmlString)
        XCTAssertTrue(try EditCommandList(element: root, shownAs: XMLElement(xmlString: shown), changedTo: XMLElement(xmlString: shown)).isEmpty)
        let edited = try XMLElement(xmlString: shown.replacingOccurrences(of: ">a<", with: ">A<"))
        try apply(EditCommandList(element: root, shownAs: XMLElement(xmlString: shown), changedTo: edited), to: mixed)
        XCTAssertEqual(root.xmlString, "<svg macsvgid=\"0\"><text macsvgid=\"1\">A<tspan macsvgid=\"2\"></tspan> <tspan macsvgid=\"3\"></tspan> b<tspan macsvgid=\"4\"></tspan>c</text></svg>")
    }

    func testLongList() throws {
        let document = try Self.document("<svg macsvgid=\"0\">\((1...4000).map { "<g macsvgid='\($0)'><rect macsvgid='r\($0)'/></g>" }.joined())</svg>")
        let root = try XCTUnwrap(document.rootElement())
        let start = Date()
        try apply(EditCommandList(removedNodes: Array((root.children ?? []).dropFirst())), to: document)
        XCTAssertEqual(root.childCount, 1)
        XCTAssertLessThan(Date().timeIntervalSince(start), 20)
        print("4000 elements removed, back and again: \(Date().timeIntervalSince(start)) s")
    }

    // MARK: - messages

    /// Other copies of macSVG must be able to read these, so their form must not change by accident.
    func testMessageFormat() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        func message(_ command: EditCommand) throws -> String { String(decoding: try encoder.encode(command), as: UTF8.self) }

        XCTAssertEqual(try message(.setAttribute(element: "r", name: "x", value: "9")),
            #"{"setAttribute":{"element":"r","name":"x","value":"9"}}"#)
        XCTAssertEqual(try message(.setAttribute(element: "r", name: "x", value: nil)), #"{"setAttribute":{"element":"r","name":"x"}}"#)
        XCTAssertEqual(try message(.setText(node: .child(EditPlace(parent: "t", index: 0)), text: "a")),
            #"{"setText":{"node":{"child":{"_0":{"index":0,"parent":"t"}}},"text":"a"}}"#)
        XCTAssertEqual(try message(.insert(Self.rect("n"), at: EditPlace(parent: "g", index: 1))),
            #"{"insert":{"_0":{"content":{"element":{"attributes":[{"name":"macsvgid","value":"n"}],"children":[],"name":"rect","namespaces":[]}}},"at":{"index":1,"parent":"g"}}}"#)
        XCTAssertEqual(try message(.setName(element: "r", name: "g")), #"{"setName":{"element":"r","name":"g"}}"#)
        XCTAssertEqual(try message(.move(node: .element("r"), to: EditPlace(parent: nil, index: 1))),
            #"{"move":{"node":{"element":{"_0":"r"}},"to":{"index":1}}}"#)
    }

    // MARK: - many commands

    func testTextNodesSideBySide() throws {
        // parsing would join these, and the places in later commands would be wrong
        let document = try Self.document()
        let ts = EditPlace(parent: "ts", index: 0)
        let inverses = try EditCommand.apply([
            .insert(EditNode(.text("1")), at: ts), .insert(EditNode(.text("2")), at: ts), .remove(node: .element("ts")),
        ], to: document).map(\.command)
        _ = try inverses[0].apply(to: document)
        XCTAssertEqual(document.rootElement()?.elements(forName: "text").first?.elements(forName: "tspan").first?.childCount, 3)
        _ = try inverses[1].apply(to: document)
        _ = try inverses[2].apply(to: document)
        XCTAssertEqual(Self.text(document), Self.text(try Self.document()))
    }

    func testManyChangesInSample() throws {
        for seed in 1...40 {
            try checkManyChanges(to: Self.document(), copy: Self.document(), count: 60, seed: UInt64(seed), name: "seed \(seed)")
        }
    }

    /// The SVG files in the repository, read as macSVG does when it opens a file.
    func testManyChangesInFiles() throws {
        try checkManyChangesInFiles(options: [.nodePreserveCDATA, .nodeLoadExternalEntitiesNever])
    }

    /// The same files, read as macSVG does for Undo. Then white space is kept, but hidden.
    func testManyChangesInFilesWithHiddenSpace() throws {
        try checkManyChangesInFiles(options: [.nodePreserveCDATA, .nodePreserveWhitespace, .nodeLoadExternalEntitiesNever])
    }

    private func checkManyChangesInFiles(options: XMLNode.Options) throws {
        let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("macSVG/Resources")
        let files = (FileManager.default.enumerator(at: resources, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
            .filter { $0.pathExtension == "svg" }.sorted { $0.path < $1.path }
        try XCTSkipIf(files.isEmpty, "The tests are not running in the repository")

        func read(_ file: URL) -> XMLDocument? {
            guard let document = try? XMLDocument(contentsOf: file, options: options), document.rootElement() != nil else { return nil }
            for (number, node) in ((try? document.nodes(forXPath: "//*")) ?? []).enumerated() {
                (node as? XMLElement)?.addAttribute(XMLNode.attribute(withName: "macsvgid", stringValue: "id\(number)") as! XMLNode)
            }
            return document
        }
        var checked = 0
        for (number, file) in files.enumerated() {
            try autoreleasepool {
                guard let document = read(file), let copy = read(file) else { return }
                try checkManyChanges(to: document, copy: copy, count: 15, seed: UInt64(number + 1), name: file.lastPathComponent)
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, files.count / 2)
    }

    /// Makes changes by chance in the document, sends each one to `copy`, a second reading of the same file, and then undoes them all.
    private func checkManyChanges(to document: XMLDocument, copy: XMLDocument, count: Int, seed: UInt64, name: String) throws {
        var random = Generator(state: seed)
        let before = Self.text(document)
        var inverses: [EditCommand] = []

        for step in 1...count {
            let command = try Self.randomCommand(in: document, step: step, random: &random)
            do {
                inverses.append(try command.apply(to: document))
                _ = try sent(command).apply(to: copy)
            } catch EditCommandError.cannotMoveIntoItself, EditCommandError.notAllowedAtTopLevel, EditCommandError.unsupportedNode {
                continue
            }
        }
        XCTAssertGreaterThan(inverses.count, count / 4, name)
        XCTAssertNotEqual(Self.text(document), before, name)
        assertSame(Self.text(copy), Self.text(document), "a copy that gets the same commands, \(name)")
        for inverse in inverses.reversed() {
            _ = try sent(inverse).apply(to: document)
        }
        assertSame(Self.text(document), before, "after undoing \(inverses.count) commands, \(name)")
    }

    /// Shows only where long texts begin to differ.
    private func assertSame(_ text: String, _ expected: String, _ message: String) {
        guard text != expected else { return }
        let start = max(0, zip(text, expected).prefix { $0 == $1 }.count - 60)
        XCTFail("\(message): \(text.dropFirst(start).prefix(160).debugDescription) is not \(expected.dropFirst(start).prefix(160).debugDescription)")
    }

    static func randomCommand(in document: XMLDocument, step: Int, random: inout Generator) throws -> EditCommand {
        let elements = try document.nodes(forXPath: "//*").compactMap { $0 as? XMLElement }
        let element = try XCTUnwrap(elements.randomElement(using: &random))
        let id = try XCTUnwrap(element.attribute(forName: "macsvgid")?.stringValue)
        let other = try XCTUnwrap(elements.randomElement(using: &random))
        let place = EditPlace(parent: other.attribute(forName: "macsvgid")?.stringValue, index: Int.random(in: 0...other.childCount, using: &random))
        let texts = ["", " ", "a<b>&\"'", "é🎨", "line\nline", "\t1 2"]
        let text = texts.randomElement(using: &random)!
        let children = element.children ?? []
        let child = children.indices.randomElement(using: &random)

        switch Int.random(in: 0..<8, using: &random) {
        case 0:
            let names = (element.attributes ?? []).compactMap(\.name).filter { $0 != "macsvgid" }
            return .setAttribute(element: id, name: names.randomElement(using: &random) ?? "x", value: Bool.random(using: &random) ? text : nil)
        case 1:
            return .setAttribute(element: id, name: "new\(step)", value: text, position: Int.random(in: 0...3, using: &random))
        case 2:
            let nodes: [EditNode] = [EditNode(.text(text)), EditNode(.cdata("a<b")), EditNode(.comment("c \(step)"), spaceBefore: "\n "), Self.rect("new\(step)"),
                Self.group("new\(step)", [EditNode(.text(text)), Self.rect("in\(step)")])]
            return .insert(nodes.randomElement(using: &random)!, at: place)
        case 3 where child != nil:
            if children[child!].kind != .element { return .setText(node: .child(EditPlace(parent: id, index: child!)), text: "t\(step)") }
            return .remove(node: .child(EditPlace(parent: id, index: child!)))
        case 4 where child != nil:
            return .remove(node: .child(EditPlace(parent: id, index: child!)))
        case 5 where child != nil:
            // its place after the move must not count the node itself
            let index = other === element ? min(place.index, children.count - 1) : place.index
            return .move(node: .child(EditPlace(parent: id, index: child!)), to: EditPlace(parent: place.parent, index: index))
        case 6 where element.parent !== other:
            return .move(node: .element(id), to: place)
        default:
            return .setAttribute(element: id, name: "y", value: "\(step)")
        }
    }
}

/// Gives the same numbers in every run.
struct Generator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
