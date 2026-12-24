//
//  EditUndoTests.swift
//  macSVGTests
//

import XCTest

final class EditUndoTests: XCTestCase {
    private typealias Commands = EditCommandTests

    private func set(_ name: String, _ value: String?, _ element: String = "r") -> EditCommandList {
        EditCommandList([.setAttribute(element: element, name: name, value: value)])
    }

    // MARK: - steps

    /// Makes the changes as one step, takes it back, and does it again. Returns the commands of the step.
    @discardableResult
    private func check(_ changes: [EditCommandList], line: UInt = #line) throws -> [EditCommand] {
        let document = try Commands.document()
        let before = Commands.text(document)
        var step: EditUndoStep?
        for change in changes {
            let inverse = try change.apply(to: document)
            if let step { step.add(inverse) } else { step = EditUndoStep(inverse: inverse) }
        }
        let after = Commands.text(document)
        let undo = try XCTUnwrap(step).inverse
        let redo = EditUndoStep(inverse: try undo.apply(to: document))
        XCTAssertEqual(Commands.text(document), before, "undo", line: line)
        _ = try redo.inverse.apply(to: document)
        XCTAssertEqual(Commands.text(document), after, "redo", line: line)
        return undo.commands
    }

    func testDragIsSmall() throws {
        let drag = (1...500).map { EditCommandList([
            .setAttribute(element: "r", name: "x", value: "\($0)"), .setAttribute(element: "r", name: "rx", value: "\($0)"),
        ]) }
        let undo = try check(drag)
        XCTAssertEqual(Set(undo), [.setAttribute(element: "r", name: "x", value: "1"), .setAttribute(element: "r", name: "rx", value: nil)])
    }

    func testAttributeOrder() throws {
        // removed and added again: it is at the end now, but was first
        XCTAssertEqual(try check([set("x", "5"), set("x", nil), set("x", "6"), set("x", "7")]).count, 3)
        try check([set("x", nil), set("x", "6"), set("y", nil), set("y", "1"), set("x", "8")])
        try check([set("new", "1"), set("new", nil), set("new", "2")])
        try check([set("new", nil), set("new", "2"), set("new", "3")])
    }

    func testStepWithOtherCommands() throws {
        let place = EditPlace(parent: "root", index: 1)
        try check([
            EditCommandList([.insert(Commands.rect("n"), at: place)]), set("width", "1", "n"), set("width", "2", "n"),
            EditCommandList([.move(node: .element("n"), to: EditPlace(parent: "g", index: 0))]), set("width", "3", "n"), set("x", "3"),
            EditCommandList([.remove(node: .element("g"))]),
        ])
        let undo = try check([set("x", "2"), EditCommandList([.remove(node: .element("ts"))]), set("x", "3"), set("x", "4")])
        XCTAssertEqual(undo.count, 3)
    }

    func testDrawingIsOneCommand() throws {
        let place = EditPlace(parent: "root", index: 1)
        let drag = (1...50).map { set("width", "\($0)", "n") }
        let undo = try check([EditCommandList([.insert(Commands.rect("n"), at: place)])] + drag)
        XCTAssertEqual(undo, [.remove(node: .element("n"))])

        // the same identifier as an element that was there before
        try check([EditCommandList([.remove(node: .element("r"))]), EditCommandList([.insert(Commands.rect("r"), at: place)])]
            + [set("x", "8"), set("x", "9"), set("y", nil)])
    }

    func testStepsWithManyChanges() throws {
        for seed in 1...60 {
            var random = Generator(state: UInt64(seed))
            let document = try Commands.document()
            let before = Commands.text(document)
            var step: EditUndoStep?
            for number in 1...40 {
                let command = try Commands.randomCommand(in: document, step: number, random: &random)
                guard let inverse = try? EditCommandList([command]).apply(to: document) else { continue }
                if let step { step.add(inverse) } else { step = EditUndoStep(inverse: inverse) }
            }
            _ = try XCTUnwrap(step).inverse.apply(to: document)
            XCTAssertEqual(Commands.text(document), before, "seed \(seed)")
        }
    }

    // MARK: - snapshots

    /// The nodes, because the same text can have other nodes. Line breaks in attributes count as spaces, as in XML.
    private func nodes(_ document: XMLDocument) throws -> [EditNode] {
        func plain(_ node: EditNode) -> EditNode {
            guard case let .element(name, namespaces, attributes, children, spaceAtEnd) = node.content else { return node }
            let plainAttributes = attributes.map {
                EditAttribute(name: $0.name, value: String($0.value.map { $0.isWhitespace ? " " : $0 }))
            }
            return EditNode(.element(name: name, namespaces: namespaces, attributes: plainAttributes,
                children: children.map(plain), spaceAtEnd: spaceAtEnd), spaceBefore: node.spaceBefore)
        }
        return try (document.children ?? []).map { plain(try EditNode($0)) }
    }

    func testSnapshotKeepsNodes() throws {
        for (parent, content) in [("ts", EditNode(.text("next"))), ("g", EditNode(.text(" "))), ("g", EditNode(.text(""))),
                                  ("s", EditNode(.cdata("a]]>b"))), ("s", EditNode(.cdata("a"))), ("g", EditNode(.cdata(""))), ("g", EditNode(.text("a\r\nb"))),
                                  ("g", EditNode(.text("before the end"))), ("t", EditNode(.text("x"))), ("ts", EditNode(.comment("c"), spaceBefore: " "))] {
            let document = try Commands.document()
            _ = try EditCommand.insert(content, at: EditPlace(parent: parent, index: 1)).apply(to: document)
            let before = try nodes(document)
            let snapshot = UndoSnapshot(document: document)
            _ = try EditCommand.remove(node: .element("g")).apply(to: document)
            for _ in 1...2 {        // it can be used again
                try snapshot.restore(document)
                XCTAssertEqual(try nodes(document), before, "\(content)")
                _ = try EditCommand.setAttribute(element: "root", name: "width", value: "9").apply(to: document)
            }
        }
    }

    func testSnapshotKeepsCommentsOutsideRoot() throws {
        let document = try Commands.document(Commands.sample + "<!--after-->")
        let before = Commands.text(document)
        try UndoSnapshot(document: document).restore(document)
        XCTAssertEqual(Commands.text(document), before)
    }

    func testSnapshotThatCannotBeRead() throws {
        let document = try Commands.document()
        document.rootElement()?.addAttribute(XMLNode.attribute(withName: "none:a", stringValue: "1") as! XMLNode)
        let before = Commands.text(document)
        XCTAssertThrowsError(try UndoSnapshot(document: document).restore(document))
        XCTAssertEqual(Commands.text(document), before)
    }

    /// Edits with commands and edits with snapshots, undone and redone in any order.
    func testBothKindsOfUndo() throws {
        enum Undo { case step(EditUndoStep), snapshot(UndoSnapshot) }
        for seed in 1...80 {
            var random = Generator(state: UInt64(seed))
            let document = try Commands.document()
            var undo: [Undo] = [], redo: [Undo] = []
            var states = [try nodes(document)]      // after each edit that is not undone
            var undone: [[EditNode]] = []

            func takeBack(_ item: Undo) throws -> Undo {
                switch item {
                case let .step(step):
                    return .step(EditUndoStep(inverse: try step.inverse.apply(to: document)))
                case let .snapshot(snapshot):
                    let now = UndoSnapshot(document: document)
                    try snapshot.restore(document)
                    return .snapshot(now)
                }
            }
            for number in 1...60 {
                switch Int.random(in: 0..<5, using: &random) {
                case 0 where !undo.isEmpty:
                    redo.append(try takeBack(undo.removeLast()))
                    undone.append(states.removeLast())
                case 1 where !redo.isEmpty:
                    undo.append(try takeBack(redo.removeLast()))
                    states.append(undone.removeLast())
                case 2:
                    let snapshot = UndoSnapshot(document: document)
                    let command = try Commands.randomCommand(in: document, step: number, random: &random)
                    guard (try? command.apply(to: document)) != nil else { continue }
                    undo.append(.snapshot(snapshot)); redo = []; undone = []
                    states.append(try nodes(document))
                default:
                    let command = try Commands.randomCommand(in: document, step: number, random: &random)
                    guard let inverse = try? EditCommandList([command]).apply(to: document) else { continue }
                    undo.append(.step(EditUndoStep(inverse: inverse))); redo = []; undone = []
                    states.append(try nodes(document))
                }
                let now = "\(try nodes(document))", expected = "\(try XCTUnwrap(states.last))"
                guard now == expected else {
                    let start = max(0, zip(now, expected).prefix { $0 == $1 }.count - 150)
                    return XCTFail("seed \(seed), change \(number): \(now.dropFirst(start).prefix(300)) is not \(expected.dropFirst(start).prefix(300))")
                }
            }
        }
    }
}
