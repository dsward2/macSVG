//
//  ElementLockTests.swift
//  macSVGTests
//

import XCTest

final class ElementLockTests: XCTestCase {
    private func document() throws -> XMLDocument {
        try EditCommandTests.document("""
        <svg macsvgid="root" xmlns:sodipodi="http://sodipodi.sourceforge.net/DTD/sodipodi-0.dtd"><g macsvgid="g" id="G" data-locked="true"><rect macsvgid="r" id="R"/><text macsvgid="t">a</text></g>\
        <g macsvgid="outer"><circle macsvgid="c" sodipodi:insensitive="true"/><path macsvgid="p"/></g></svg>
        """)
    }

    private func element(_ id: String, _ document: XMLDocument) throws -> XMLElement {
        try XCTUnwrap(document.element(withID: id, index: nil))
    }

    /// The explanation, or nil if the commands are possible
    private func refusal(_ commands: EditCommand...) throws -> String? {
        do { try ElementLock.check(EditCommandList(commands), in: document()) } catch { return error.localizedDescription }
        return nil
    }

    func testWhatIsLocked() throws {
        let document = try document()
        for id in ["g", "r", "t", "c"] { XCTAssertTrue(ElementLock.isLocked(try element(id, document)), id) }
        for id in ["root", "outer", "p"] { XCTAssertFalse(ElementLock.isLocked(try element(id, document)), id) }
        XCTAssertTrue(ElementLock.isLocked(try element("t", document).child(at: 0)))
        XCTAssertFalse(ElementLock.isLocked(nil))
        XCTAssertFalse(ElementLock.hasOwnLock(try element("r", document)))
    }

    func testRefusedCommands() throws {
        let place = EditPlace(parent: "outer", index: 0), rect = EditCommandTests.rect("new")
        for command: EditCommand in [
            .setAttribute(element: "g", name: "x", value: "1"), .setAttribute(element: "r", name: "x", value: nil),
            .setAttribute(element: "c", name: "r", value: "1"), .setName(element: "r", name: "a"),
            .setText(node: .child(EditPlace(parent: "t", index: 0)), text: "b"),
            .insert(rect, at: EditPlace(parent: "g", index: 0)), .remove(node: .element("r")), .remove(node: .element("g")),
            .remove(node: .element("outer")), .remove(node: .child(EditPlace(parent: "t", index: 0))),
            .move(node: .element("r"), to: place), .move(node: .element("p"), to: EditPlace(parent: "g", index: 0)),
            // The padlock of the group must be opened first
            .setAttribute(element: "r", name: ElementLock.attributeName, value: "true")
        ] { XCTAssertNotNil(try refusal(command), "\(command)") }
        // Unlocking and changing at once would go around the lock
        XCTAssertNotNil(try refusal(.setAttribute(element: "g", name: ElementLock.attributeName, value: nil),
                                    .setAttribute(element: "g", name: "x", value: "1")))
    }

    func testPossibleCommands() throws {
        let place = EditPlace(parent: "outer", index: 0), rect = EditCommandTests.rect("new")
        for command: EditCommand in [
            .setAttribute(element: "outer", name: "x", value: "1"), .setAttribute(element: "p", name: "d", value: "M0 0"),
            .insert(rect, at: place), .remove(node: .element("p")), .move(node: .element("outer"), to: EditPlace(parent: "root", index: 0)),
            .setAttribute(element: "g", name: ElementLock.attributeName, value: nil),
            .setAttribute(element: "p", name: ElementLock.attributeName, value: "true")
        ] { XCTAssertNil(try refusal(command), "\(command)") }
        XCTAssertNil(try refusal(.insert(rect, at: place), .setAttribute(element: "new", name: "x", value: "1")))
    }

    func testExplanations() throws {
        let end = " To change it, click the padlock checkbox in the outline."
        XCTAssertEqual(try refusal(.setAttribute(element: "g", name: "x", value: "1")), "<g id=\"G\"> is locked." + end)
        XCTAssertEqual(try refusal(.setAttribute(element: "r", name: "x", value: "1")), "<rect id=\"R\"> is in <g id=\"G\">, which is locked." + end)
        XCTAssertEqual(try refusal(.remove(node: .element("outer"))), "<g> contains <circle>, which is locked." + end)
        let error = ElementIsLockedError(element: try element("g", document()), locked: try element("g", document()))
        XCTAssertNotNil(ElementLock.explanation(ofRefusal: error as NSError))
        XCTAssertNil(ElementLock.explanation(ofRefusal: EditCommandError.noSuchNode as NSError))
        XCTAssertNil(ElementLock.explanation(ofRefusal: nil))
    }

    func testLockAndUnlock() throws {
        let document = try document()
        for id in ["p", "c", "g"] {
            let before = EditCommandTests.text(document), element = try element(id, document), wasLocked = ElementLock.hasOwnLock(element)
            let commands = ElementLock.commands(toLock: !wasLocked, element: element)
            XCTAssertTrue(ElementLock.canChange(by: commands))
            XCTAssertNoThrow(try ElementLock.check(commands, in: document))
            let inverse = try commands.apply(to: document)
            XCTAssertEqual(ElementLock.hasOwnLock(element), !wasLocked, id)
            _ = try inverse.apply(to: document)
            XCTAssertEqual(EditCommandTests.text(document), before)
        }
        XCTAssertFalse(ElementLock.canChange(by: EditCommandList([.setAttribute(element: "p", name: "d", value: "")])))
    }
}
