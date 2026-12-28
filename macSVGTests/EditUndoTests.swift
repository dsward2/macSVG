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

    /// Takes back a step after which nothing else has changed. Returns the step for Redo.
    private func takeBack(_ step: EditUndoStep, in document: XMLDocument, line: UInt = #line) throws -> EditUndoStep {
        let result = step.takeBack(in: document)
        XCTAssertEqual(result.commands.commands, step.inverse.commands, line: line)
        XCTAssertEqual(result.conflicts, [], line: line)
        return EditUndoStep(inverse: result.inverse)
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
        let undo = try XCTUnwrap(step).inverse.commands
        let redo = try takeBack(try XCTUnwrap(step), in: document)
        XCTAssertEqual(Commands.text(document), before, "undo", line: line)
        _ = try takeBack(redo, in: document)
        XCTAssertEqual(Commands.text(document), after, "redo", line: line)
        return undo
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
            _ = try takeBack(try XCTUnwrap(step), in: document)
            XCTAssertEqual(Commands.text(document), before, "seed \(seed)")
        }
    }

    // MARK: - many steps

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

    /// Edits undone and redone in any order.
    func testManySteps() throws {
        for seed in 1...80 {
            var random = Generator(state: UInt64(seed))
            let document = try Commands.document()
            var undo: [EditUndoStep] = [], redo: [EditUndoStep] = []
            var states = [try nodes(document)]      // after each edit that is not undone
            var undone: [[EditNode]] = []

            for number in 1...60 {
                switch Int.random(in: 0..<5, using: &random) {
                case 0 where !undo.isEmpty:
                    redo.append(try takeBack(undo.removeLast(), in: document))
                    undone.append(states.removeLast())
                case 1 where !redo.isEmpty:
                    undo.append(try takeBack(redo.removeLast(), in: document))
                    states.append(undone.removeLast())
                default:
                    let commands = EditCommandList([try Commands.randomCommand(in: document, step: number, random: &random)])
                    guard let inverse = try? commands.apply(to: document) else { continue }
                    let now = try nodes(document)
                    if commands.changeNothing(inverse: inverse) {
                        XCTAssertEqual(now, states.last, "seed \(seed), change \(number) is not empty")
                        continue
                    }
                    undo.append(EditUndoStep(inverse: inverse)); redo = []; undone = []
                    states.append(now)
                }
                let now = "\(try nodes(document))", expected = "\(try XCTUnwrap(states.last))"
                guard now == expected else {
                    let start = max(0, zip(now, expected).prefix { $0 == $1 }.count - 150)
                    return XCTFail("seed \(seed), change \(number): \(now.dropFirst(start).prefix(300)) is not \(expected.dropFirst(start).prefix(300))")
                }
            }
        }
    }

    // MARK: - changes by others

    private static let shared = """
        <svg macsvgid="root"><defs macsvgid="d"/><rect macsvgid="a" x="1"/><rect macsvgid="b" x="1"/><!--c--><g macsvgid="g">\
        <circle macsvgid="c" r="1"/></g><text macsvgid="t">ab<tspan macsvgid="ts">X</tspan>cd</text></svg>
        """

    /// Makes `mine` as one step, then `others`, and takes back the step. Then does it again, and takes that back.
    private func checkOthers(_ mine: [EditCommand], others: [EditCommand], undone: String, conflicts: Int = 0, line: UInt = #line) throws {
        let document = try XMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace)
        let step = EditUndoStep(inverse: try EditCommandList(mine).apply(to: document))
        _ = try EditCommandList(others).apply(to: document)
        let before = Commands.text(document)

        let result = step.takeBack(in: document)
        func body() throws -> String { try XCTUnwrap(document.rootElement()).children?.map { $0.xmlString(options: .nodePreserveCDATA) }.joined() ?? "" }
        let short = try body().replacingOccurrences(of: "macsvgid=", with: "")
        XCTAssertEqual(short, undone, line: line)
        XCTAssertEqual(result.conflicts.count, conflicts, "\(result.conflicts)", line: line)

        let after = Commands.text(document)
        let redo = EditUndoStep(inverse: result.inverse).takeBack(in: document)
        XCTAssertEqual(Commands.text(document), before, "redo", line: line)
        XCTAssertEqual(redo.conflicts, [], line: line)
        XCTAssertEqual(EditUndoStep(inverse: redo.inverse).takeBack(in: document).conflicts, [], line: line)
        XCTAssertEqual(Commands.text(document), after, "undo again", line: line)
    }

    private func change(_ element: String, _ name: String, _ value: String?) -> EditCommand { .setAttribute(element: element, name: name, value: value) }
    private func rect(_ id: String, _ parent: String, _ index: Int) -> EditCommand { .insert(Commands.rect(id), at: EditPlace(parent: parent, index: index)) }
    private func move(_ id: String, _ parent: String, _ index: Int) -> EditCommand { .move(node: .element(id), to: EditPlace(parent: parent, index: index)) }
    private func remove(_ id: String) -> EditCommand { .remove(node: .element(id)) }
    private func text(_ index: Int) -> EditNodeReference { .child(EditPlace(parent: "t", index: index)) }

    private let defs = "<defs \"d\"></defs>", a = "<rect \"a\" x=\"1\"></rect>", b = "<rect \"b\" x=\"1\"></rect>", comment = "<!--c-->"
    private let g = "<g \"g\"><circle \"c\" r=\"1\"></circle></g>", t = "<text \"t\">ab<tspan \"ts\">X</tspan>cd</text>"
    private func added(_ id: String) -> String { "<rect \"\(id)\"></rect>" }

    func testAttributesOfOthers() throws {
        let rest = b + comment + g + t
        try checkOthers([change("a", "x", "2")], others: [change("a", "y", "9"), change("b", "x", "9")],
                  undone: defs + "<rect \"a\" x=\"1\" y=\"9\"></rect>" + "<rect \"b\" x=\"9\"></rect>" + comment + g + t)
        // The value of the other one stays, the rest is taken back
        try checkOthers([change("a", "x", "2"), change("a", "y", "2")], others: [change("a", "x", "9")], undone: defs + "<rect \"a\" x=\"9\"></rect>" + rest, conflicts: 1)
        try checkOthers([change("a", "x", nil)], others: [change("a", "x", "9")], undone: defs + "<rect \"a\" x=\"9\"></rect>" + rest, conflicts: 1)
        try checkOthers([change("a", "x", "2")], others: [change("a", "x", nil)], undone: defs + "<rect \"a\"></rect>" + rest, conflicts: 1)
        // It has the old value already
        try checkOthers([change("a", "x", "2")], others: [change("a", "x", "1")], undone: defs + a + rest)
        try checkOthers([change("a", "x", "2"), .setName(element: "a", name: "q")], others: [.setName(element: "a", name: "z")],
                  undone: defs + "<z \"a\" x=\"1\"></z>" + rest, conflicts: 1)
        try checkOthers([change("a", "xmlns:q", "urn:1")], others: [change("a", "xmlns:q", "urn:2")],
                  undone: defs + "<rect xmlns:q=\"urn:2\" \"a\" x=\"1\"></rect>" + rest, conflicts: 1)
        try checkOthers([change("a", "x", "2"), change("b", "x", "2")], others: [remove("a")], undone: defs + rest, conflicts: 1)
    }

    func testDragWithChangeOfOthers() throws {
        let document = try Commands.document()
        let step = EditUndoStep(inverse: try set("x", "1").apply(to: document))
        for x in 2...9 { step.add(try set("x", "\(x)").apply(to: document)) }
        _ = try set("x", "50").apply(to: document)
        let before = Commands.text(document)
        let result = step.takeBack(in: document)
        XCTAssertEqual(result.conflicts, ["The attribute x of <rect> has another value now."])
        XCTAssertTrue(result.commands.isEmpty && result.inverse.isEmpty)
        XCTAssertEqual(Commands.text(document), before)
    }

    func testPlacesOfOthers() throws {
        // Others add and remove elements before the place
        try checkOthers([remove("b")], others: [rect("n", "root", 0), rect("m", "root", 2)], undone: added("n") + defs + added("m") + a + b + comment + g + t)
        try checkOthers([remove("b")], others: [remove("a")], undone: defs + b + comment + g + t)
        try checkOthers([remove("b")], others: [remove("a"), remove("d"), rect("n", "root", 0)], undone: added("n") + b + comment + g + t)
        try checkOthers([.remove(node: .child(EditPlace(parent: "root", index: 3)))], others: [rect("n", "root", 0)], undone: added("n") + defs + a + b + comment + g + t)
        try checkOthers([.insert(EditNode(.comment("m")), at: EditPlace(parent: "root", index: 4))], others: [rect("n", "root", 0)],
                  undone: added("n") + defs + a + b + comment + g + t)
        try checkOthers([remove("c")], others: [remove("g")], undone: defs + a + b + comment + t, conflicts: 1)
        try checkOthers([rect("n", "root", 0)], others: [remove("n")], undone: defs + a + b + comment + g + t)
        try checkOthers([rect("n", "root", 0)], others: [change("n", "x", "1")], undone: defs + a + b + comment + g + t)
    }

    func testMovesOfOthers() throws {
        let circle = "<circle \"c\" r=\"1\"></circle>"
        try checkOthers([move("a", "g", 1)], others: [rect("n", "root", 0), rect("m", "g", 0)],
                  undone: added("n") + defs + a + b + comment + "<g \"g\">" + added("m") + circle + "</g>" + t)
        // moved again: to another parent, in the same one, and into something that would be inside it
        try checkOthers([move("a", "g", 1)], others: [move("a", "root", 3)], undone: defs + b + comment + a + g + t, conflicts: 1)
        try checkOthers([move("a", "root", 3)], others: [move("a", "root", 0)], undone: a + defs + b + comment + g + t, conflicts: 1)
        try checkOthers([move("a", "g", 1)], others: [remove("a")], undone: defs + b + comment + g + t, conflicts: 1)
        try checkOthers([move("c", "root", 0)], others: [move("g", "c", 0)],
                  undone: "<circle \"c\" r=\"1\"><g \"g\"></g></circle>" + defs + a + b + comment + t, conflicts: 1)
    }

    func testGroupWithElementsOfOthers() throws {
        let group: [EditCommand] = [.insert(Commands.group("n", []), at: EditPlace(parent: "root", index: 1)), move("a", "n", 0), move("b", "n", 1)]
        try checkOthers(group, others: [change("a", "y", "9")], undone: defs + "<rect \"a\" x=\"1\" y=\"9\"></rect>" + b + comment + g + t)
        // Undo must not delete what someone else has put into the group
        try checkOthers(group, others: [rect("m", "n", 1)], undone: defs + "<g \"n\">" + added("m") + "</g>" + a + b + comment + g + t, conflicts: 1)
        try checkOthers(group, others: [move("c", "n", 0)], undone: defs + "<g \"n\"><circle \"c\" r=\"1\"></circle></g>" + a + b + comment + "<g \"g\"></g>" + t, conflicts: 1)
        try checkOthers(group, others: [remove("a")], undone: defs + b + comment + g + t, conflicts: 1)
    }

    func testTextsOfOthers() throws {
        let start = defs + a + b + comment + g
        try checkOthers([.setText(node: text(0), text: "AB")], others: [rect("n", "t", 0)],
                  undone: start + "<text \"t\">" + added("n") + "ab<tspan \"ts\">X</tspan>cd</text>")
        try checkOthers([.setText(node: text(0), text: "AB")], others: [.setText(node: text(2), text: "CD")], undone: start + "<text \"t\">ab<tspan \"ts\">X</tspan>CD</text>")
        try checkOthers([.setText(node: text(0), text: "AB")], others: [.setText(node: text(0), text: "9")], undone: start + "<text \"t\">9<tspan \"ts\">X</tspan>cd</text>", conflicts: 1)

        // Deleting the <tspan> makes one text of two. If that has changed, "cd" must not be there twice.
        let document = try XMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace)
        let tspan = try XCTUnwrap(document.elements(withIDs: ["ts"])["ts"])
        let removal = try EditCommandList(removedNodes: [tspan]).commands
        XCTAssertEqual(removal.count, 3)
        try checkOthers(removal, others: [change("t", "x", "1")], undone: start + "<text \"t\" x=\"1\">ab<tspan \"ts\">X</tspan>cd</text>")
        try checkOthers(removal, others: [.setText(node: text(0), text: "abZcd")], undone: start + "<text \"t\">abZcd<tspan \"ts\">X</tspan></text>", conflicts: 1)
    }

    // MARK: - going back past a change of others

    /// Like `checkOthers`, but goes back past the changes of others where that is possible.
    private func checkGoBack(_ mine: [EditCommand], others: [EditCommand], undone: String, isWhole: Bool = true, conflicts: Int = 0, line: UInt = #line) throws {
        let document = try XMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace)
        let step = EditUndoStep(inverse: try EditCommandList(mine).apply(to: document))
        _ = try EditCommandList(others).apply(to: document)
        let before = Commands.text(document)
        let question = try XCTUnwrap(step.question(in: document), line: line)
        XCTAssertEqual(Commands.text(document), before, "the question changes nothing", line: line)
        XCTAssertEqual(question.isWhole, isWhole, line: line)
        XCTAssertFalse(question.conflicts.isEmpty, line: line)

        step.answer = .goBack
        XCTAssertNil(step.question(in: document), line: line)
        let result = step.takeBack(in: document)
        let short = try XCTUnwrap(document.rootElement()).children?.map { $0.xmlString(options: .nodePreserveCDATA) }.joined().replacingOccurrences(of: "macsvgid=", with: "")
        XCTAssertEqual(short, undone, line: line)
        XCTAssertEqual(result.conflicts.count, conflicts, "\(result.conflicts)", line: line)
        // Redo brings back the change of the other person too
        let redo = EditUndoStep(inverse: result.inverse)
        XCTAssertNil(redo.question(in: document), line: line)
        XCTAssertEqual(redo.takeBack(in: document).conflicts, [], line: line)
        XCTAssertEqual(Commands.text(document), before, "redo", line: line)
    }

    func testGoBack() throws {
        let start = defs + a + b + comment + g + t, rest = b + comment + g + t
        try checkGoBack([change("a", "x", "2")], others: [change("a", "x", "9")], undone: start)
        try checkGoBack([change("a", "x", "2")], others: [change("a", "x", nil)], undone: start)
        try checkGoBack([change("a", "x", "2"), change("b", "y", "2")], others: [change("a", "x", "9"), change("b", "z", "3")],
                        undone: defs + a + "<rect \"b\" x=\"1\" z=\"3\"></rect>" + comment + g + t, isWhole: false)
        try checkGoBack([.setName(element: "a", name: "q")], others: [.setName(element: "a", name: "z")], undone: start)
        try checkGoBack([move("a", "g", 1)], others: [move("a", "root", 3)], undone: start)
        // A deleted element does not come back, but the rest does
        try checkGoBack([change("a", "x", "2"), change("b", "x", "2")], others: [remove("a"), change("b", "x", "9")], undone: defs + rest, conflicts: 1)
        let text = EditNodeReference.child(EditPlace(parent: "ts", index: 0))
        try checkGoBack([.setText(node: text, text: "Y")], others: [.setText(node: text, text: "Z")], undone: start)
    }

    func testNoQuestion() throws {
        func question(_ mine: [EditCommand], _ others: [EditCommand]) throws -> EditUndoQuestion? {
            let document = try XMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace)
            let step = EditUndoStep(inverse: try EditCommandList(mine).apply(to: document))
            _ = try EditCommandList(others).apply(to: document)
            return step.question(in: document)
        }
        XCTAssertNil(try question([change("a", "x", "2")], []))
        XCTAssertNil(try question([change("a", "x", "2")], [change("a", "y", "9")]))
        XCTAssertNil(try question([change("a", "x", "2")], [change("a", "x", "1")]))
        // Going back is not possible, or would delete something of someone else
        XCTAssertNil(try question([change("a", "x", "2")], [remove("a")]))
        XCTAssertNil(try question([rect("n", "root", 0)], [move("a", "n", 0)]))
        // It cannot be moved into itself
        XCTAssertNil(try question([move("c", "root", 0)], [move("g", "c", 0)]))
        // Not clear which text it was
        XCTAssertNil(try question([.setText(node: text(0), text: "AB")], [.setText(node: text(0), text: "9")]))
    }

    /// Two people change the same attribute in turn, and one of them goes back to the start.
    func testTakingTurns() throws {
        let document = try Commands.document()
        func x() -> String? { document.elements(withIDs: ["r"])["r"]?.attribute(forName: "x")?.stringValue }
        let start = x()
        let first = EditUndoStep(inverse: try set("x", "1").apply(to: document))
        let other = EditUndoStep(inverse: try set("x", "2").apply(to: document))
        let second = EditUndoStep(inverse: try set("x", "3").apply(to: document))
        XCTAssertNil(second.question(in: document))
        _ = second.takeBack(in: document)
        XCTAssertEqual(x(), "2")
        XCTAssertNotNil(first.question(in: document))
        // The other person takes the change back: nothing to ask anymore
        let redo = EditUndoStep(inverse: other.takeBack(in: document).inverse)
        XCTAssertNil(first.question(in: document))
        _ = redo.takeBack(in: document)
        first.answer = .goBack
        XCTAssertEqual(first.takeBack(in: document).conflicts, [])
        XCTAssertEqual(x(), start)
    }

    /// Random steps, and in between, others add elements and attributes. Undo of all steps must leave those, and
    /// everything that was there at the start as it was.
    func testManyChangesOfOthers() throws {
        func isOther(_ name: String?) -> Bool { name?.hasPrefix("other") ?? false }
        /// Each element without what others have added
        func own(_ document: XMLDocument, _ ids: Set<String>) -> [String: [String]] {
            document.elements(withIDs: ids).mapValues { element in
                [element.name ?? ""] + (element.attributes ?? []).filter { !isOther($0.name) }.map(\.xmlString).sorted()
                    + (element.children ?? []).compactMap { $0 as? XMLElement }.compactMap(\.identifier).filter(ids.contains)
            }
        }
        for seed in 1...150 {
            var random = Generator(state: UInt64(seed))
            let document = try Commands.document()
            let ids = try XCTUnwrap(document.rootElement()).elementIDs
            let start = own(document, ids)
            var steps: [EditUndoStep] = []
            for number in 1...40 {
                if Bool.random(using: &random) {
                    let command = try Commands.randomCommand(in: document, step: number, random: &random)
                    if let inverse = try? EditCommandList([command]).apply(to: document) { steps.append(EditUndoStep(inverse: inverse)) }
                    continue
                }
                let all = try document.nodes(forXPath: "//*").compactMap { $0 as? XMLElement }
                let element = try XCTUnwrap(all.randomElement(using: &random)), id = try XCTUnwrap(element.identifier)
                let index = Int.random(in: 0...element.childCount, using: &random)
                _ = try EditCommandList([Bool.random(using: &random) ? change(id, "other\(number)", "1") : rect("other\(number)", id, index)]).apply(to: document)
            }
            let others = try XCTUnwrap(document.rootElement()).elementIDs.filter(isOther)
            for step in steps.reversed() {
                let before = Commands.text(document)
                let result = step.takeBack(in: document)
                let after = Commands.text(document)
                _ = EditUndoStep(inverse: result.inverse).takeBack(in: document)
                XCTAssertEqual(Commands.text(document), before, "redo, seed \(seed)")
                _ = step.takeBack(in: document)
                XCTAssertEqual(Commands.text(document), after, "undo again, seed \(seed)")
            }
            let end = own(document, ids)
            for id in ids { XCTAssertEqual(end[id], start[id], "seed \(seed)") }
            XCTAssertTrue(try XCTUnwrap(document.rootElement()).elementIDs.isSuperset(of: others), "seed \(seed)")
        }
    }

    // MARK: - changes that change nothing

    func testChangeNothing() throws {
        let document = try Commands.document()
        let before = Commands.text(document)
        func changesNothing(_ commands: [EditCommand], line: UInt = #line) throws -> Bool {
            let list = EditCommandList(commands)
            let inverse = try list.apply(to: document)
            let result = list.changeNothing(inverse: inverse)
            XCTAssertEqual(Commands.text(document) == before, result, line: line)
            _ = try inverse.apply(to: document)
            XCTAssertEqual(Commands.text(document), before, line: line)
            return result
        }
        let r = try XCTUnwrap(document.elements(withIDs: ["r"])["r"])
        let x = try XCTUnwrap(r.attribute(forName: "x")?.stringValue), y = try XCTUnwrap(r.attribute(forName: "y")?.stringValue)
        let place = try r.place()
        func set(_ name: String, _ value: String?) -> EditCommand { .setAttribute(element: "r", name: name, value: value) }

        XCTAssertTrue(try changesNothing([set("x", x)]))
        XCTAssertTrue(try changesNothing([set("none", nil)]))
        XCTAssertTrue(try changesNothing([set("x", x), set("y", y), .setName(element: "r", name: "rect")]))
        XCTAssertTrue(try changesNothing([.move(node: .element("r"), to: place)]))
        XCTAssertTrue(try changesNothing([]))

        XCTAssertFalse(try changesNothing([set("x", x + "1")]))
        XCTAssertFalse(try changesNothing([set("x", nil)]))
        XCTAssertFalse(try changesNothing([set("none", "")]))
        XCTAssertFalse(try changesNothing([set("x", x), set("y", y + "1")]))
        XCTAssertFalse(try changesNothing([.remove(node: .element("r"))]))
        XCTAssertFalse(try changesNothing([.move(node: .element("r"), to: EditPlace(parent: "root", index: 0))]))
    }
}
