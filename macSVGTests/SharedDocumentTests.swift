//
//  SharedDocumentTests.swift
//  macSVGTests
//

import XCTest

final class SharedDocumentTests: XCTestCase {
    private typealias Commands = EditCommandTests

    // MARK: - a network that is not reliable

    /// One owner and some followers. Messages are sent as JSON, can be lost, arrive twice, or in another order.
    private final class Network {
        let owner: SharedDocumentOwner
        let ownerApp: App
        var followers: [(follower: SharedDocumentFollower, app: App)] = []
        var loss = 0.0, twice = 0.0, delay = 0
        var random: Generator
        private(set) var sizes: [Int] = []
        private(set) var copies = 0
        private var messages: [(time: Int, data: Data, deliver: (SharingMessage) -> Void)] = []
        private var time = 0

        init(_ document: XMLDocument, followers count: Int, seed: Int = 1, stepsKept: Int = 2000, mayEdit: Bool = true) {
            random = Generator(state: UInt64(seed))
            owner = SharedDocumentOwner(document, stepsKept: stepsKept)
            ownerApp = App(document)
            owner.delegate = ownerApp
            owner.send = { [unowned self] message, name in
                if offline.contains(Int(name)! + 1) { return }
                if case .copy = message { copies += 1 }
                post(message) { [unowned self] in followers[Int(name)!].follower.receive($0) }
            }
            for _ in 0..<count { addFollower(mayEdit: mayEdit) }
        }

        /// The people without a connection, by their index in `documents`
        private(set) var offline: Set<Int> = []

        func disconnect(_ index: Int) { offline.insert(index) }

        func connect(_ index: Int) {
            guard offline.remove(index) != nil else { return }
            followers[index - 1].follower.didReturn()
        }

        func addFollower(mayEdit: Bool = true) {
            let follower = SharedDocumentFollower(), app = App(nil), name = "\(followers.count)"
            follower.delegate = app
            let index = followers.count + 1
            follower.isConnected = { [unowned self] in !offline.contains(index) }
            follower.send = { [unowned self] message in if !offline.contains(index) { post(message) { [unowned self] in owner.receive($0, from: name) } } }
            followers.append((follower, app))
            owner.add(name, mayEdit: mayEdit)
        }

        private func post(_ message: SharingMessage, _ deliver: @escaping (SharingMessage) -> Void) {
            let data = try! JSONEncoder().encode(message)
            sizes.append(data.count)
            for _ in 0..<(Double.random(in: 0..<1, using: &random) < twice ? 2 : 1) where Double.random(in: 0..<1, using: &random) >= loss {
                messages.append((time + Int.random(in: 0...delay, using: &random), data, deliver))
            }
        }

        /// Delivers what is due, and then lets everyone send.
        func run(checks: Bool = false) {
            time += 1
            let due = messages.filter { $0.time < time }
            messages.removeAll { $0.time < time }
            for message in due { message.deliver(try! JSONDecoder().decode(SharingMessage.self, from: message.data)) }
            if checks { owner.check() } else { owner.flush() }
            for (follower, _) in followers { if checks { follower.check() } else { follower.flush() } }
        }

        /// No more losses and edits, until everything has arrived.
        func settle() {
            loss = 0
            // Each Undo waits for the answer to the edit before it
            var rounds = 0
            repeat {
                for number in 1...60 + 10 * delay { run(checks: number.isMultiple(of: 3)) }
                rounds += 1
            } while rounds < 30 && followers.contains { $0.follower.hasUnconfirmedEdits || $0.follower.step != owner.step }
        }

        /// 0 is the owner.
        var documents: [XMLDocument?] { [owner.document] + followers.map(\.follower.document) }
        var apps: [App] { [ownerApp] + followers.map(\.app) }

        /// An edit in a copy. Returns false if the document does not allow it.
        @discardableResult
        func edit(_ index: Int, _ commands: [EditCommand]) -> Bool {
            guard let document = documents[index] else { return false }
            var placed: [PlacedCommand] = []
            guard let inverse = try? EditCommand.apply(commands, to: document, willApply: { command, elements in
                placed.append(PlacedCommand(sharing: command, in: document, index: elements, isOffline: offline.contains(index)))
            }) else { return false }
            apps[index].didApply(commands)
            let list = EditCommandList(inverses: inverse)
            didEdit(index, placed, list)
            apps[index].steps.append(EditUndoStep(inverse: list))
            return true
        }

        /// Returns the step for Redo, and what stays.
        @discardableResult
        func undo(_ index: Int, _ step: EditUndoStep? = nil, isRedo: Bool = false) -> (redo: EditUndoStep, conflicts: [String])? {
            guard let document = documents[index], let step = step ?? apps[index].steps.popLast() else { return nil }
            let result = step.takeBack(in: document, sharing: true, isOffline: offline.contains(index))
            apps[index].didApply(result.commands.commands)
            let undo = SharedUndo(step, isRedo: isRedo)
            didEdit(index, result.shared, result.inverse, undo, mustFit: result.mustFit)
            undo.didTakeBack(result)
            return (result.oppositeStep, result.conflicts)
        }

        private func didEdit(_ index: Int, _ placed: [PlacedCommand], _ inverse: EditCommandList, _ undo: SharedUndo? = nil, mustFit: Bool = false) {
            if index == 0 { owner.didEdit(placed) } else {
                inverse.origin = followers[index - 1].follower.didEdit(placed, inverse: inverse.commands, undo: undo, mustFit: mustFit)
            }
        }
    }

    /// Stands in for a window. It keeps its own copy of the document, and changes it only with the commands it is told.
    private final class App: SharedDocumentDelegate {
        var shown: XMLDocument?
        var refused: [String] = [], refusedTexts: [String] = []
        var changes: [[EditCommand]] = []
        var steps: [EditUndoStep] = []
        var sharedDocumentIsBusy = false
        var sharedDocumentTakesEdits = true

        init(_ document: XMLDocument?) { shown = document?.copy() as? XMLDocument }

        func didApply(_ commands: [EditCommand]) {
            guard let shown else { return XCTFail("nothing shown yet") }
            for command in commands { XCTAssertNoThrow(try command.apply(to: shown)) }
        }
        func sharedDocumentWillChange() {}
        func sharedDocumentDidChange(_ commands: [EditCommand]) { changes.append(commands); didApply(commands) }
        func sharedDocumentWasReplaced(by document: XMLDocument) { shown = document.copy() as? XMLDocument }
        var notUndone: [SharedUndo] = [], reasons: [String?] = []
        func sharedDocumentDidNotUndo(_ undos: [SharedUndo], reason: String?) {
            notUndone += undos
            steps += undos.reversed().map(\.step)
            reasons.append(reason)
        }
        func sharedDocumentDidRefuse(_ reasons: [String], texts: [String]) { refused += reasons; refusedTexts += texts }
    }

    /// The nodes, because the same text can have other nodes
    private func nodes(_ document: XMLDocument) throws -> String {
        try (document.children ?? []).map { "\(try EditNode($0))" }.joined().replacing(/\\[ntr]/, with: " ")
    }

    private func checkSame(_ network: Network, _ message: String = "", line: UInt = #line) throws {
        let expected = try nodes(network.owner.document)
        for (index, document) in network.documents.enumerated() {
            let document = try XCTUnwrap(document, message, line: line)
            for (name, text) in [("document", try nodes(document)), ("window", try nodes(try XCTUnwrap(network.apps[index].shown)))] where text != expected {
                let start = max(0, zip(text, expected).prefix { $0 == $1 }.count - 150)
                return XCTFail("\(message), steps \([network.owner.step] + network.followers.map(\.follower.step)), unconfirmed \(network.followers.map(\.follower.hasUnconfirmedEdits)), \(name) \(index): \(text.dropFirst(start).prefix(300)) is not \(expected.dropFirst(start).prefix(300))", line: line)
            }
            XCTAssertEqual(document.editFingerprint, network.owner.document.editFingerprint, message, line: line)
        }
        for (follower, _) in network.followers {
            XCTAssertFalse(follower.hasUnconfirmedEdits, message, line: line)
            XCTAssertEqual(follower.step, network.owner.step, message, line: line)
        }
    }

    // MARK: - random edits

    /// `TEST_RUNNER_MORE_SEEDS=1000` tries others too.
    private func seeds(_ usual: ClosedRange<Int>) -> [Int] {
        let more = Int(ProcessInfo.processInfo.environment["MORE_SEEDS"] ?? "") ?? 0
        return more == 0 ? Array(usual) : usual.map { $0 + more }
    }

    /// Returns how many complete copies were sent, and how many edits were made.
    @discardableResult
    private func runRandomEdits(seed: Int, people: Int, loss: Double, twice: Double, delay: Int, stepsKept: Int = 2000,
                                document: XMLDocument? = nil, holds: Bool = false, losses: Bool = false) throws -> (copies: Int, edits: Int) {
        let network = Network(try document ?? Commands.document(), followers: people, seed: seed, stepsKept: stepsKept)
        network.settle()
        XCTAssertEqual(network.copies, people)
        (network.loss, network.twice, network.delay) = (loss, twice, delay)
        var random = Generator(state: UInt64(seed + 1000)), edits = 0
        let holders = SharedPeopleOwner(name: "0") { network.owner.document }
        for index in 1...people { holders.add("\(index - 1)", name: "\(index)", mayEdit: true) }
        if holds { network.owner.reasonToRefuse = { holders.reasonToRefuse($0, from: $1) } }
        for number in 1...120 {
            for index in 0...people {
                guard let document = network.documents[index] else { continue }
                if losses, index > 0, Int.random(in: 0..<20, using: &random) == 0 {
                    network.offline.contains(index) ? network.connect(index) : network.disconnect(index)
                }
                if holds && Int.random(in: 0..<8, using: &random) == 0 {
                    let elements = try document.nodes(forXPath: "//*").compactMap { ($0 as? XMLElement)?.identifier }
                    let held = Bool.random(using: &random) ? [elements.randomElement(using: &random)].compactMap { $0 } : []
                    if index == 0 { holders.own.held = held } else {
                        holders.receive(.activity(number: number, SharedActivity(held: held)), from: "\(index - 1)")
                    }
                }
                switch Int.random(in: 0..<10, using: &random) {
                case 0...3:
                    // Two at once are one edit
                    var commands: [EditCommand] = []
                    for part in 0..<Int.random(in: 1...2, using: &random) {
                        commands.append(try Commands.randomCommand(in: document, step: number * 100 + index * 10 + part, random: &random))
                    }
                    if network.edit(index, commands) { edits += 1 }
                case 4:
                    network.undo(index)
                    edits += 1
                case 5:
                    // A drag: some changes before the next message is sent
                    let elements = try document.nodes(forXPath: "//*").compactMap { ($0 as? XMLElement)?.identifier }
                    let element = try XCTUnwrap(elements.randomElement(using: &random))
                    for x in 1...4 { network.edit(index, [.setAttribute(element: element, name: "x", value: "\(number).\(index)\(x)")]) }
                    edits += 1
                case 6:
                    network.apps[index].sharedDocumentIsBusy = Bool.random(using: &random)
                default:
                    break
                }
            }
            network.run(checks: number.isMultiple(of: 5))
        }
        for app in network.apps { app.sharedDocumentIsBusy = false }
        for index in 1...people { network.connect(index) }
        // Nobody holds something forever, and an edit made offline waits for that
        if losses { network.owner.reasonToRefuse = { _, _ in nil } }
        network.settle()
        try checkSame(network, "seed \(seed)")
        XCTAssertFalse(network.followers.contains { $0.follower.hasUnconfirmedEdits }, "seed \(seed)")
        return (network.copies - people, edits)
    }

    func testReliableNetwork() throws {
        for seed in seeds(1...15) {
            let result = try runRandomEdits(seed: seed, people: 1 + seed % 4, loss: 0, twice: 0, delay: 0)
            // Another copy would hide a mistake
            XCTAssertEqual(result.copies, 0, "seed \(seed)")
            XCTAssertGreaterThan(result.edits, 50)
        }
    }

    func testLateMessages() throws {
        for seed in seeds(41...55) {
            XCTAssertEqual(try runRandomEdits(seed: seed, people: 1 + seed % 4, loss: 0, twice: 0.1, delay: 6).copies, 0, "seed \(seed)")
        }
    }

    func testLostMessages() throws {
        for seed in seeds(81...100) {
            XCTAssertEqual(try runRandomEdits(seed: seed, people: 1 + seed % 4, loss: 0.3, twice: 0.1, delay: 4).copies, 0, "seed \(seed)")
        }
    }

    /// Someone falls so far behind that the owner does not have the steps anymore.
    /// The owner refuses some of the edits, because someone else holds the element.
    func testRandomHolds() throws {
        var copies = 0
        for seed in seeds(201...215) {
            copies += try runRandomEdits(seed: seed, people: 2 + seed % 2, loss: 0, twice: 0.1, delay: 4, holds: true).copies
        }
        XCTAssertEqual(copies, 0)
        for seed in seeds(216...225) { try runRandomEdits(seed: seed, people: 3, loss: 0.3, twice: 0.1, delay: 4, holds: true) }
    }

    func testFewStepsKept() throws {
        var copies = 0
        for seed in seeds(141...150) {
            copies += try runRandomEdits(seed: seed, people: 3, loss: 0.5, twice: 0.1, delay: 4, stepsKept: 8).copies
        }
        XCTAssertGreaterThan(copies, 10)
    }

    /// An edit that is applied to the same document again gives the same, also after it was a message, and it is one
    /// step to take it back.
    func testSameResultInACopy() throws {
        for seed in seeds(1...50) {
            var random = Generator(state: UInt64(seed))
            let document = try Commands.document()
            let copy = try DocumentCopy(document).makeDocument()
            var steps: [EditUndoStep] = []
            for number in 1...40 {
                var placed: [PlacedCommand] = []
                if Int.random(in: 0..<4, using: &random) == 0, let step = steps.popLast() {
                    placed = step.takeBack(in: document, sharing: true).shared
                } else {
                    var commands: [EditCommand] = []
                    for part in 0..<Int.random(in: 1...2, using: &random) {
                        commands.append(try Commands.randomCommand(in: document, step: number * 10 + part, random: &random))
                    }
                    guard let inverse = try? EditCommand.apply(commands, to: document, willApply: { command, index in
                        placed.append(PlacedCommand(sharing: command, in: document, index: index))
                    }) else { continue }
                    steps.append(EditUndoStep(inverse: EditCommandList(inverses: inverse)))
                }
                let before = try nodes(copy)
                let edit = try JSONDecoder().decode(SharedEdit.self, from: try JSONEncoder().encode(SharedEdit(placed)))
                let result = edit.apply(to: copy)
                guard result.commands.count == placed.count, result.conflicts.isEmpty, try nodes(copy) == nodes(document) else {
                    return XCTFail("seed \(seed), edit \(number): \(result) is not \(placed), before: \(before)")
                }
                XCTAssertEqual(copy.editFingerprint, document.editFingerprint)
                for command in result.inverse { _ = try command.apply(to: copy) }
                XCTAssertEqual(try nodes(copy), before)
                _ = edit.apply(to: copy)
            }
        }
    }

    // MARK: - offline

    func testRandomLossesOfTheConnection() throws {
        for seed in seeds(1...30) {
            try runRandomEdits(seed: seed, people: 3, loss: 0.1, twice: 0.05, delay: 3, stepsKept: seed.isMultiple(of: 3) ? 20 : 2000,
                               holds: seed.isMultiple(of: 2), losses: true)
        }
    }

    private static let drawing = """
        <svg macsvgid="root"><rect macsvgid="a" id="a" x="1" y="1"/><g macsvgid="g" id="g"><circle macsvgid="c" id="c" r="5"/></g>\
        <path macsvgid="p" id="p" d="M0 0 L10 10 L20 0"/><text macsvgid="t" id="t">one</text></svg>
        """

    /// One person makes edits offline, while the owner makes others. Returns the network after everything has arrived.
    private func offline(_ own: [[EditCommand]], owner: [[EditCommand]], mayEdit: Bool = true, line: UInt = #line) throws -> Network {
        let network = Network(try XMLDocument(xmlString: Self.drawing), followers: 2)
        network.settle()
        network.disconnect(1)
        for commands in own { XCTAssertTrue(network.edit(1, commands), line: line); network.run() }
        for commands in owner { XCTAssertTrue(network.edit(0, commands), line: line); network.run() }
        for number in 1...30 { network.run(checks: number.isMultiple(of: 5)) }
        XCTAssertGreaterThan(network.followers[0].follower.numberOfOfflineEdits, 0, line: line)
        if !mayEdit { network.owner.setMayEdit(false, for: "0") }
        network.connect(1)
        network.settle()
        try checkSame(network, line: line)
        XCTAssertEqual(network.followers[0].follower.numberOfOfflineEdits, 0, line: line)
        return network
    }

    private func value(_ network: Network, _ id: String, _ name: String) -> String? {
        network.owner.document.element(withID: id, index: nil)?.attributeValue(name)
    }

    private func set(_ id: String, _ name: String, _ value: String?) -> [EditCommand] { [change(id, name, value)] }

    private func new(_ name: String, _ id: String, x: String) -> EditNode {
        EditNode(.element(name: name, namespaces: [], attributes: [EditAttribute(name: "macsvgid", value: id), EditAttribute(name: "x", value: x)], children: []))
    }

    func testOfflineEditsOfOtherThings() throws {
        let added = new("rect", "new", x: "7")
        let network = try offline([set("a", "x", "2"), set("p", "d", "M0 0 L10 15 L20 0"), [.insert(added, at: EditPlace(parent: "g", index: 0))]],
                                  owner: [set("a", "y", "3"), set("p", "d", "M0 0 L10 10 L25 0"), set("g", "opacity", "0.5")])
        XCTAssertEqual(value(network, "a", "x"), "2")
        XCTAssertEqual(value(network, "a", "y"), "3")
        XCTAssertEqual(value(network, "p", "d")?.filter { $0 != "," }, "M0 0 L10 15 L25 0", "Everyone keeps their points")
        XCTAssertEqual(value(network, "new", "x"), "7")
        XCTAssertEqual(network.apps.flatMap(\.refused), [])
    }

    func testOfflineEditsOfTheSameThing() throws {
        let network = try offline([set("a", "x", "2"), set("a", "x", "4"), set("a", "y", "9")], owner: [set("a", "x", "3")])
        XCTAssertEqual(value(network, "a", "x"), "3", "The others did not see the edit, and went on from theirs")
        XCTAssertEqual(value(network, "a", "y"), "9")
        XCTAssertEqual(network.apps[1].refused, ["The attribute x of <rect id=\"a\"> has another value now."])
        XCTAssertEqual(network.apps[2].refused, [])
    }

    func testOfflineDeletion() throws {
        var network = try offline([[.remove(node: .element("g"))]], owner: [set("a", "x", "3")])
        XCTAssertNil(network.owner.document.element(withID: "g", index: nil))
        for owner in [set("c", "r", "8"), set("g", "opacity", "0.5")] {
            network = try offline([[.remove(node: .element("g"))]], owner: [owner])
            XCTAssertNotNil(network.owner.document.element(withID: "c", index: nil), "The work of others is not deleted")
            XCTAssertEqual(network.apps[1].refused, ["<g id=\"g\"> was changed, so it was not deleted."])
        }
        network = try offline([set("c", "r", "8")], owner: [[.remove(node: .element("g"))]])
        XCTAssertNil(network.owner.document.element(withID: "g", index: nil))
        XCTAssertEqual(network.apps[1].refused, ["An element was deleted."])
        // Other content of the same element, such as from Edit XML, does not make a second one
        let added = new("g", "g", x: "7")
        network = try offline([[.remove(node: .element("g")), .insert(added, at: EditPlace(parent: "root", index: 1))]], owner: [set("c", "r", "8")])
        XCTAssertEqual(value(network, "c", "r"), "8")
        XCTAssertEqual(try network.owner.document.nodes(forXPath: "//*[@macsvgid='g']").count, 1)
    }

    func testUndoOffline() throws {
        let network = Network(try XMLDocument(xmlString: Self.drawing), followers: 1)
        network.settle()
        network.disconnect(1)
        for x in 2...4 { network.edit(1, set("a", "x", "\(x)")); network.run() }
        network.edit(1, set("c", "r", "6"))
        for _ in 1...4 { network.undo(1); network.run() }
        network.edit(0, set("a", "x", "30"))
        network.connect(1)
        network.settle()
        try checkSame(network)
        XCTAssertEqual(value(network, "a", "x"), "30")
        XCTAssertEqual(value(network, "c", "r"), "5")
        XCTAssertEqual(network.apps[1].refused, [], "Nothing was changed in the end")

        // Undo of an offline edit after the return
        network.disconnect(1)
        network.edit(1, set("a", "y", "50"))
        network.run()
        network.edit(0, set("a", "x", "31"))
        network.connect(1)
        network.settle()
        XCTAssertEqual(value(network, "a", "y"), "50")
        network.undo(1)
        network.settle()
        try checkSame(network)
        XCTAssertEqual(value(network, "a", "y"), "1")
        XCTAssertEqual(value(network, "a", "x"), "31")
    }

    /// A drag is one edit, however long it takes. Thousands of edits arrive in groups, after a new copy.
    func testManyOfflineEdits() throws {
        let network = Network(try XMLDocument(xmlString: Self.drawing), followers: 1)
        network.settle()
        network.disconnect(1)
        for x in 1...500 { network.edit(1, set("a", "x", "\(x)")); network.run() }
        XCTAssertEqual(network.followers[0].follower.numberOfOfflineEdits, 1)
        for number in 1...1500 {
            network.edit(1, [.insert(new("rect", "n\(number)", x: "1"), at: EditPlace(parent: "g", index: 0))])
        }
        XCTAssertEqual(network.followers[0].follower.numberOfOfflineEdits, 1501)
        network.edit(0, set("a", "y", "8"))
        let copies = network.copies
        network.connect(1)
        network.settle()
        try checkSame(network)
        XCTAssertEqual(network.copies, copies + 1)
        XCTAssertEqual(network.owner.document.element(withID: "g", index: nil)?.childCount, 1501)
        XCTAssertEqual(network.apps[1].refused, [])
    }

    func testPermissionEndsWhileOffline() throws {
        let network = try offline([set("a", "x", "2"), set("c", "r", "8")], owner: [set("a", "y", "3")], mayEdit: false)
        XCTAssertEqual(value(network, "a", "x"), "1")
        XCTAssertEqual(Set(network.apps[1].refused), ["The owner of the document does not allow changes."])
    }

    /// Someone who came back does not lose an edit because another person is dragging the element just now.
    func testOfflineEditWaitsForAHold() throws {
        let network = Network(try XMLDocument(xmlString: Self.drawing), followers: 1)
        network.settle()
        network.disconnect(1)
        network.edit(1, set("a", "x", "2"))
        var isHeld = true
        network.owner.reasonToRefuse = { _, _ in isHeld ? "held" : nil }
        network.connect(1)
        for number in 1...60 { network.run(checks: number.isMultiple(of: 5)) }
        XCTAssertEqual(value(network, "a", "x"), "1")
        isHeld = false
        network.settle()
        try checkSame(network)
        XCTAssertEqual(value(network, "a", "x"), "2")
        XCTAssertEqual(network.apps[1].refused, [])
    }

    // MARK: - the same thing changed by two people

    private static let shared = """
        <svg macsvgid="root"><rect macsvgid="a" x="1"/><rect macsvgid="b" x="1"/><g macsvgid="g"><circle macsvgid="c"/></g>\
        <text macsvgid="t">ab<tspan macsvgid="ts">X</tspan>cd</text></svg>
        """

    /// The owner makes its edit first, but the follower does not know yet. Returns what both have in the end.
    @discardableResult
    private func checkBoth(owner: [EditCommand], follower: [EditCommand], _ expected: String, refused: Int = 0, line: UInt = #line) throws -> Network {
        let network = Network(try OutlineXMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace), followers: 2)
        network.settle()
        XCTAssertTrue(network.edit(0, owner), line: line)
        network.owner.flush()
        XCTAssertTrue(network.edit(1, follower), line: line)
        network.settle()
        try checkSame(network, line: line)
        let text = try XCTUnwrap(network.owner.document.rootElement()).children?.map(\.xmlString).joined().replacingOccurrences(of: "macsvgid=", with: "")
        XCTAssertEqual(text, expected, line: line)
        XCTAssertEqual(network.apps[1].refused.count, refused, "\(network.apps[1].refused)", line: line)
        XCTAssertEqual(network.copies, 2, line: line)
        return network
    }

    private func change(_ element: String, _ name: String, _ value: String?) -> EditCommand { .setAttribute(element: element, name: name, value: value) }
    private func rect(_ id: String, _ parent: String, _ index: Int) -> EditCommand { .insert(Commands.rect(id), at: EditPlace(parent: parent, index: index)) }
    private func move(_ id: String, _ parent: String, _ index: Int) -> EditCommand { .move(node: .element(id), to: EditPlace(parent: parent, index: index)) }
    private func remove(_ id: String) -> EditCommand { .remove(node: .element(id)) }
    private func text(_ index: Int) -> EditNodeReference { .child(EditPlace(parent: "t", index: index)) }

    private let a = "<rect \"a\" x=\"1\"></rect>", b = "<rect \"b\" x=\"1\"></rect>", c = "<circle \"c\"></circle>"
    private let g = "<g \"g\"><circle \"c\"></circle></g>", t = "<text \"t\">ab<tspan \"ts\">X</tspan>cd</text>"
    private func added(_ id: String) -> String { "<rect \"\(id)\"></rect>" }

    func testAttributes() throws {
        try checkBoth(owner: [change("a", "x", "2")], follower: [change("b", "x", "3")], "<rect \"a\" x=\"2\"></rect><rect \"b\" x=\"3\"></rect>" + g + t)
        try checkBoth(owner: [change("a", "y", "2")], follower: [change("a", "z", "3")], "<rect \"a\" x=\"1\" y=\"2\" z=\"3\"></rect>" + b + g + t)
        // The last one wins
        try checkBoth(owner: [change("a", "x", "2")], follower: [change("a", "x", "3")], "<rect \"a\" x=\"3\"></rect>" + b + g + t)
        try checkBoth(owner: [change("a", "x", nil)], follower: [change("a", "x", "3")], "<rect \"a\" x=\"3\"></rect>" + b + g + t)
        try checkBoth(owner: [.setName(element: "a", name: "p")], follower: [.setName(element: "a", name: "q")], "<q \"a\" x=\"1\"></q>" + b + g + t)
    }

    func testDeletionWins() throws {
        try checkBoth(owner: [remove("a")], follower: [change("a", "x", "3")], b + g + t, refused: 1)
        try checkBoth(owner: [change("a", "x", "3")], follower: [remove("a")], b + g + t)
        try checkBoth(owner: [remove("a")], follower: [change("a", "x", "3"), change("b", "x", "3")], "<rect \"b\" x=\"3\"></rect>" + g + t, refused: 1)
        try checkBoth(owner: [remove("a")], follower: [remove("a"), remove("b")], g + t)
        try checkBoth(owner: [remove("g")], follower: [rect("n", "g", 0)], a + b + t, refused: 1)
        try checkBoth(owner: [remove("g")], follower: [move("a", "g", 0)], a + b + t, refused: 1)
        try checkBoth(owner: [rect("n", "g", 0)], follower: [remove("g")], a + b + t)
        // Replaced by a changed element, such as after editing its XML: it must not come back
        let changed = EditNode(.element(name: "q", namespaces: [], attributes: [EditAttribute(name: "macsvgid", value: "a")], children: []))
        try checkBoth(owner: [remove("a")], follower: [remove("a"), .insert(changed, at: EditPlace(parent: "root", index: 0))], b + g + t, refused: 1)
        // It is not lost if the changed one cannot be added
        try checkBoth(owner: [move("c", "root", 0)], follower: [remove("g"), .insert(Commands.group("g", [Commands.rect("c")]), at: EditPlace(parent: "root", index: 2))],
                      c + a + b + "<g \"g\"></g>" + t, refused: 1)
    }

    func testPlaces() throws {
        try checkBoth(owner: [rect("n", "root", 0)], follower: [rect("m", "root", 1)], added("n") + a + added("m") + b + g + t)
        try checkBoth(owner: [rect("n", "root", 1)], follower: [rect("m", "root", 1)], a + added("m") + added("n") + b + g + t)
        try checkBoth(owner: [remove("a")], follower: [rect("m", "root", 1)], added("m") + b + g + t)
        try checkBoth(owner: [move("t", "root", 0)], follower: [move("a", "g", 1)], t + b + "<g \"g\">" + c + a + "</g>")
        try checkBoth(owner: [move("a", "g", 0)], follower: [move("a", "root", 3)], b + g + t + a)
        // Into each other
        try checkBoth(owner: [.insert(Commands.group("h", []), at: EditPlace(parent: "root", index: 0)), move("g", "h", 0)], follower: [move("b", "g", 1)],
                      "<g \"h\"><g \"g\">" + c + b + "</g></g>" + a + t)
        try checkBoth(owner: [move("a", "b", 0)], follower: [move("b", "a", 0)], "<rect \"b\" x=\"1\">" + a + "</rect>" + g + t, refused: 1)
    }

    func testTexts() throws {
        try checkBoth(owner: [.setText(node: text(0), text: "1")], follower: [.setText(node: text(0), text: "2")], a + b + g + "<text \"t\">1<tspan \"ts\">X</tspan>cd</text>", refused: 1)
        try checkBoth(owner: [.setText(node: text(0), text: "1")], follower: [.setText(node: text(2), text: "2")], a + b + g + "<text \"t\">1<tspan \"ts\">X</tspan>2</text>")
        try checkBoth(owner: [rect("n", "t", 0)], follower: [.setText(node: text(0), text: "2")], a + b + g + "<text \"t\">" + added("n") + "2<tspan \"ts\">X</tspan>cd</text>")
    }

    func testRefusedTextIsNotLost() throws {
        let network = try checkBoth(owner: [.setText(node: text(0), text: "1")], follower: [change("a", "x", "1"), .setText(node: text(0), text: "2")],
                                    a + b + g + "<text \"t\">1<tspan \"ts\">X</tspan>cd</text>", refused: 1)
        XCTAssertEqual(network.apps[1].refusedTexts, ["2"])
    }

    // MARK: - Undo

    /// The owner makes its edit first, but the follower does not know yet, and takes back its own edit later. That gives
    /// what the owner made, and Redo gives what both made.
    private func checkUndo(owner: [EditCommand], follower: [EditCommand], _ both: String, conflicts: Int = 0, line: UInt = #line) throws {
        let alone = Network(try OutlineXMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace), followers: 1)
        alone.settle()
        XCTAssertTrue(alone.edit(0, owner), line: line)

        let network = try checkBoth(owner: owner, follower: follower, both, line: line)
        let text = try nodes(network.owner.document)
        let undone = try XCTUnwrap(network.undo(1))
        XCTAssertEqual(undone.conflicts.count, conflicts, "\(undone.conflicts)", line: line)
        network.settle()
        try checkSame(network, line: line)
        XCTAssertEqual(try nodes(network.owner.document), try nodes(alone.owner.document), line: line)
        let redone = try XCTUnwrap(network.undo(1, undone.redo))
        XCTAssertEqual(redone.conflicts, [], line: line)
        network.settle()
        try checkSame(network, line: line)
        XCTAssertEqual(try nodes(network.owner.document), text, line: line)
        XCTAssertEqual(network.copies, 2, line: line)
    }

    func testUndoKeepsWhatCameBefore() throws {
        let ax2 = "<rect \"a\" x=\"2\"></rect>", ax3 = "<rect \"a\" x=\"3\"></rect>"
        try checkUndo(owner: [change("a", "x", "2")], follower: [change("a", "x", "3")], ax3 + b + g + t)
        try checkUndo(owner: [change("a", "x", nil)], follower: [change("a", "x", "3")], ax3 + b + g + t)
        try checkUndo(owner: [change("a", "x", "2")], follower: [change("a", "x", nil)], "<rect \"a\"></rect>" + b + g + t)
        try checkUndo(owner: [change("a", "y", "2")], follower: [change("a", "y", "3")], "<rect \"a\" x=\"1\" y=\"3\"></rect>" + b + g + t)
        try checkUndo(owner: [change("a", "x", "2")], follower: [change("a", "x", "3"), change("a", "x", "4")], "<rect \"a\" x=\"4\"></rect>" + b + g + t)
        try checkUndo(owner: [change("b", "x", "2")], follower: [change("a", "x", "2")], ax2 + "<rect \"b\" x=\"2\"></rect>" + g + t)
        try checkUndo(owner: [.setName(element: "a", name: "p")], follower: [.setName(element: "a", name: "q")], "<q \"a\" x=\"1\"></q>" + b + g + t)
        // An element comes back as the other person left it
        try checkUndo(owner: [change("a", "x", "2")], follower: [remove("a")], b + g + t)
        try checkUndo(owner: [rect("n", "g", 0)], follower: [remove("g")], a + b + t)
        try checkUndo(owner: [move("a", "g", 0)], follower: [remove("g")], b + t)
        // Deleted by both: it stays deleted
        try checkUndo(owner: [remove("a")], follower: [remove("a")], b + g + t, conflicts: 1)
        try checkUndo(owner: [remove("a")], follower: [remove("a"), remove("b")], g + t, conflicts: 1)
        // To the place where the other person moved it
        try checkUndo(owner: [move("a", "g", 0)], follower: [move("a", "root", 3)], b + g + t + a)
    }

    private func value(_ network: Network, _ name: String = "x", of id: String = "a") -> String? {
        network.owner.document.element(withID: id, index: nil)?.attributeValue(name)
    }

    /// A follower takes back its edit before the change of the owner has arrived.
    func testUndoBeforeTheOtherChangeArrives() throws {
        let network = Network(try OutlineXMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace), followers: 2)
        network.settle()
        let app = network.apps[1]
        network.edit(1, [change("a", "x", "20")])
        network.settle()
        network.edit(0, [change("a", "x", "30")])
        let step = try XCTUnwrap(app.steps.last)
        network.undo(1)
        network.settle()
        try checkSame(network)
        XCTAssertEqual(value(network), "30")
        XCTAssertTrue(app.notUndone.count == 1 && app.notUndone[0].step === step && !app.notUndone[0].isRedo)
        XCTAssertEqual(app.reasons, [nil])
        XCTAssertEqual(app.refused, [])
        // Now there is a question
        let document = try XCTUnwrap(network.documents[1])
        XCTAssertNotNil(step.question(in: document))
        step.answer = .goBack
        network.undo(1, step)
        network.settle()
        try checkSame(network)
        XCTAssertEqual(value(network), "1")
        XCTAssertEqual(app.notUndone.count, 1)
    }

    /// The same for Redo, and for a change of the other follower
    func testRedoBeforeTheOtherChangeArrives() throws {
        let network = Network(try OutlineXMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace), followers: 2)
        network.settle()
        network.edit(1, [change("a", "x", "20")])
        network.settle()
        let redo = try XCTUnwrap(network.undo(1)).redo
        network.settle()
        XCTAssertEqual(value(network), "1")
        network.edit(2, [change("a", "x", "30")])
        network.run()
        network.undo(1, redo, isRedo: true)
        network.settle()
        try checkSame(network)
        XCTAssertEqual(value(network), "30")
        XCTAssertEqual(network.apps[1].notUndone.map(\.isRedo), [true])
    }

    /// The other change comes even before the edit that Undo takes back, so Undo goes back to that.
    func testUndoWaitsForItsEdit() throws {
        let network = Network(try OutlineXMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace), followers: 1)
        network.settle()
        let app = network.apps[1]
        network.edit(0, [change("a", "x", "30")])
        network.edit(1, [change("a", "x", "20")])
        network.undo(1)
        network.settle()
        try checkSame(network)
        XCTAssertEqual(app.notUndone.count, 1)
        let step = try XCTUnwrap(app.notUndone.first?.step), document = try XCTUnwrap(network.documents[1])
        XCTAssertNil(step.question(in: document))
        network.undo(1, step)
        network.settle()
        try checkSame(network)
        XCTAssertEqual(value(network), "30")
        // And its numbers go on
        network.edit(1, [change("a", "x", "40")])
        network.settle()
        XCTAssertEqual(value(network), "40")
    }

    func testManyUndosBeforeTheOtherChangeArrives() throws {
        let network = Network(try OutlineXMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace), followers: 1)
        network.settle()
        let app = network.apps[1]
        for x in ["20", "21", "22"] {
            network.edit(1, [change("a", "x", x)])
            network.settle()
        }
        let steps = app.steps
        network.edit(0, [change("a", "x", "30")])
        network.followers[0].follower.flush()
        for _ in 1...2 { network.undo(1); network.followers[0].follower.flush() }
        network.settle()
        try checkSame(network)
        XCTAssertEqual(value(network), "30")
        XCTAssertEqual(app.notUndone.map(\.step), [steps[2], steps[1]])
        // An edit after the Undo: that stays, and there is a message, because the step has no place on the list
        app.notUndone = []
        network.edit(1, [change("a", "x", "40")])
        network.settle()
        network.edit(0, [change("a", "x", "50")])
        network.undo(1)
        network.edit(1, [change("a", "y", "60")])
        network.settle()
        try checkSame(network)
        XCTAssertEqual([value(network), value(network, "y")], ["50", "60"])
        XCTAssertEqual(app.notUndone.count, 0)
        XCTAssertEqual(app.refused.count, 1)
    }

    /// Undo of a new group must not delete what someone else has just put into it.
    func testUndoKeepsNewContent() throws {
        for isOnlyAttribute in [false, true] {
            let network = Network(try OutlineXMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace), followers: 1)
            network.settle()
            network.edit(1, [rect("n", "root", 0)])
            network.settle()
            network.edit(0, [isOnlyAttribute ? change("a", "x", "30") : rect("m", "n", 0)])
            network.undo(1)
            network.settle()
            try checkSame(network)
            XCTAssertEqual(network.apps[1].notUndone.count, isOnlyAttribute ? 0 : 1)
            XCTAssertEqual(network.owner.document.element(withID: "n", index: nil) == nil, isOnlyAttribute)
        }
    }

    /// Undo that the owner refuses for another reason goes back on the list, with the reason.
    func testRefusedUndo() throws {
        let network = Network(try OutlineXMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace), followers: 1)
        network.settle()
        network.edit(1, [change("a", "x", "20")])
        network.settle()
        network.owner.reasonToRefuse = { _, _ in "Held" }
        network.undo(1)
        network.settle()
        try checkSame(network)
        XCTAssertEqual(value(network), "20")
        XCTAssertEqual(network.apps[1].reasons, ["Held"])
    }

    /// Versions before this do not know the new fields.
    func testUndoForOlderVersions() throws {
        struct OldEdit: Codable { var commands: [PlacedCommand] }
        let document = try OutlineXMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace)
        let commands = [PlacedCommand(sharing: change("a", "x", "2"), in: document, index: nil, isComplete: true)]
        let old = try JSONDecoder().decode(OldEdit.self, from: JSONEncoder().encode(SharedEdit(commands, mustFit: true)))
        XCTAssertEqual(old.commands, commands)
        XCTAssertEqual(try JSONDecoder().decode(SharedEdit.self, from: JSONEncoder().encode(OldEdit(commands: commands))), SharedEdit(commands))
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(SharingMessage.step(SharingStep(number: 1, kind: .refused(edit: 1, reason: "a")))), as: UTF8.self).contains("isLate"))
        XCTAssertNoThrow(try JSONDecoder().decode(SharingStep.Kind.self, from: Data(#"{"refused":{"edit":1,"reason":"a"}}"#.utf8)))
    }

    /// Some Undo steps can be sent as one edit, and one drag as many.
    func testUndoOfManySteps() throws {
        for isSentAtOnce in [true, false] {
            let network = Network(try OutlineXMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace), followers: 1)
            network.settle()
            network.edit(0, [change("a", "x", "20"), change("a", "y", "20")])
            for x in ["30", "1", "31"] {
                network.edit(1, [change("a", "x", x)])
                if !isSentAtOnce { network.followers[0].follower.flush() }
            }
            network.edit(1, [change("a", "y", "31")])
            network.settle()
            var seen: [String?] = []
            for _ in 1...4 {
                XCTAssertEqual(network.undo(1)?.conflicts, [])
                network.settle()
                let element = network.owner.document.element(withID: "a", index: nil)
                seen.append("\(element?.attributeValue("x") ?? "-") \(element?.attributeValue("y") ?? "-")")
            }
            XCTAssertEqual(seen, ["31 20", "1 20", "30 20", "20 20"])
            try checkSame(network)
        }
    }

    // MARK: - points of a path

    private static let withPoints = """
        <svg macsvgid="root"><path macsvgid="p" d="M0 0L1 0L2 0L3 0L4 0L5 0"/><polyline macsvgid="q" points="0,0 1,0 2,0 3,0 4,0 5,0"/>\
        <rect macsvgid="r" style="a0:0;a1:0;a2:0;a3:0;a4:0;a5:0"/></svg>
        """
    private static let pointAttributes = [("p", "d"), ("q", "points"), ("r", "style")]

    private func numbers(_ values: [Int], _ name: String) -> String {
        values.enumerated().map { index, value in
            switch name {
            case "d": "\(index == 0 ? "M" : "L")\(index),\(value) "
            case "points": "\(index),\(value) "
            default: "a\(index):\(value);"
            }
        }.joined()
    }

    private func values(_ text: String?, _ name: String) -> [Int] {
        guard let text else { return [] }
        if name == "style" { return text.split(separator: ";").compactMap { Int($0.split(separator: ":")[1]) } }
        return text.matches(of: /[\d.]+[ ,]+(\d+)/).compactMap { Int($0.output.1) }
    }

    /// Three people, and each one changes other points. Nothing is lost, and Undo works as if they were alone.
    func testEveryoneHasOwnPoints() throws {
        for seed in seeds(1...60) {
            let document = try OutlineXMLDocument(xmlString: Self.withPoints)
            let network = Network(document, followers: 2, seed: seed)
            network.settle()
            if seed > 5 { (network.loss, network.twice, network.delay) = (0.2, 0.2, 6) }
            var random = Generator(state: UInt64(seed)), redo: [[EditUndoStep]] = [[], [], []]
            // What each person did, by attribute and point
            var states = Array(repeating: [[Int]](repeating: Array(repeating: 0, count: 6), count: 3), count: 3)
            var undoStates: [[[[Int]]]] = [[], [], []], redoStates: [[[[Int]]]] = [[], [], []]
            for number in 1...80 {
                for person in 0...2 {
                    guard let document = network.documents[person] else { continue }
                    switch Int.random(in: 0..<8, using: &random) {
                    case 0...2:
                        let attribute = Int.random(in: 0...2, using: &random), (id, name) = Self.pointAttributes[attribute]
                        let point = person + 3 * Int.random(in: 0...1, using: &random)
                        undoStates[person].append(states[person])
                        redoStates[person] = []; redo[person] = []
                        for part in 1...Int.random(in: 1...3, using: &random) {
                            var now = values(document.element(withID: id, index: nil)?.attributeValue(name), name)
                            guard now.count == 6 else { return XCTFail("seed \(seed): \(now)") }
                            now[point] = number * 100 + person * 10 + part
                            states[person][attribute][point] = now[point]
                            let step = part > 1 ? network.apps[person].steps.popLast() : nil
                            XCTAssertTrue(network.edit(person, [.setAttribute(element: id, name: name, value: numbers(now, name))]))
                            if let step, let last = network.apps[person].steps.popLast() {
                                step.add(last.inverse)
                                network.apps[person].steps.append(step)
                            }
                            // The others send something in the middle of a drag
                            if Bool.random(using: &random) { network.run() }
                        }
                    case 3 where !undoStates[person].isEmpty && network.apps[person].notUndone.isEmpty:
                        guard let result = network.undo(person) else { return XCTFail("seed \(seed)") }
                        XCTAssertEqual(result.conflicts, [], "seed \(seed)")
                        redo[person].append(result.redo)
                        redoStates[person].append(states[person])
                        states[person] = undoStates[person].removeLast()
                    case 4 where !redo[person].isEmpty:
                        guard let result = network.undo(person, redo[person].removeLast(), isRedo: true) else { return XCTFail("seed \(seed)") }
                        XCTAssertEqual(result.conflicts, [], "seed \(seed)")
                        network.apps[person].steps.append(result.redo)
                        undoStates[person].append(states[person])
                        states[person] = redoStates[person].removeLast()
                    default: break
                    }
                    // An Undo that has to start again would need the lists of the app
                    if person > 0, network.apps[person].notUndone.isEmpty, network.followers[person - 1].follower.hasUnconfirmedEdits,
                       Int.random(in: 0..<3, using: &random) == 0 { network.settle() }
                }
                network.run(checks: number.isMultiple(of: 5))
                if network.apps.contains(where: { !$0.notUndone.isEmpty }) { break }
            }
            network.settle()
            try checkSame(network, "seed \(seed)")
            // A step that did not happen is on the list again, so then only the others can be compared
            for person in 0...2 where network.apps[person].notUndone.isEmpty {
                XCTAssertEqual(network.apps[person].refused, [], "seed \(seed)")
                for (attribute, (id, name)) in Self.pointAttributes.enumerated() {
                    let now = values(network.owner.document.element(withID: id, index: nil)?.attributeValue(name), name)
                    for point in [person, person + 3] {
                        XCTAssertEqual(now.indices.contains(point) ? now[point] : -1, states[person][attribute][point], "seed \(seed), \(name), person \(person), point \(point)")
                    }
                }
            }
        }
    }

    /// Everyone changes everything, also the number of points. All copies stay the same.
    func testRandomPoints() throws {
        for seed in seeds(1...60) {
            let network = Network(try OutlineXMLDocument(xmlString: Self.withPoints), followers: 2, seed: seed)
            network.settle()
            (network.loss, network.twice, network.delay) = (0.2, 0.2, 6)
            var random = Generator(state: UInt64(seed))
            for number in 1...100 {
                for person in 0...2 {
                    guard let document = network.documents[person] else { continue }
                    let (id, name) = Self.pointAttributes.randomElement(using: &random)!
                    var now = values(document.element(withID: id, index: nil)?.attributeValue(name), name)
                    switch Int.random(in: 0..<12, using: &random) {
                    case 0...3 where !now.isEmpty:
                        for part in 1...2 {
                            now[Int.random(in: 0..<now.count, using: &random)] = Int.random(in: 0...3, using: &random) + part
                            network.edit(person, [.setAttribute(element: id, name: name, value: numbers(now, name))])
                        }
                    case 4: network.edit(person, [.setAttribute(element: id, name: name, value: numbers(now + [number], name))])
                    case 5 where now.count > 1: network.edit(person, [.setAttribute(element: id, name: name, value: numbers(now.dropLast(), name))])
                    case 6: network.edit(person, [.setAttribute(element: id, name: name, value: nil)])
                    case 7, 8: network.undo(person)
                    default: break
                    }
                }
                network.run(checks: number.isMultiple(of: 5))
            }
            network.settle()
            try checkSame(network, "seed \(seed)")
            XCTAssertEqual(network.copies, 2, "seed \(seed)")
        }
    }

    // MARK: - people

    /// One owner and some others, whose messages arrive when the test says so
    private final class People {
        let document: XMLDocument
        let owner: SharedPeopleOwner
        var followers: [SharedPeopleFollower] = []
        private var messages: [(Data, (SharingMessage) -> Void)] = []

        init(_ document: XMLDocument, _ names: [String], mayEdit: Bool = true) {
            self.document = document
            owner = SharedPeopleOwner(name: "Owner") { document }
            owner.send = { [unowned self] message, id in post(message) { [unowned self] in followers[Int(id)!].receive($0) } }
            for name in names { add(name, mayEdit: mayEdit) }
        }

        func add(_ name: String, mayEdit: Bool = true) {
            let id = "\(followers.count)", follower = SharedPeopleFollower()
            follower.send = { [unowned self] message in post(message) { [unowned self] in owner.receive($0, from: id) } }
            followers.append(follower)
            owner.add(id, name: name, mayEdit: mayEdit)
        }

        private func post(_ message: SharingMessage, _ deliver: @escaping (SharingMessage) -> Void) {
            messages.append((try! JSONEncoder().encode(message), deliver))
        }

        func deliver() {
            while !messages.isEmpty {
                let (data, deliver) = messages.removeFirst()
                deliver(try! JSONDecoder().decode(SharingMessage.self, from: data))
            }
        }
        func lose() { messages = [] }

        func settle() {
            for _ in 0..<3 {
                for follower in followers { follower.flush() }
                deliver()
                owner.flush()
                deliver()
            }
        }

        func check(silent: Set<Int> = []) {
            owner.check()
            for (index, follower) in followers.enumerated() {
                let count = messages.count
                follower.check()
                if silent.contains(index) { messages.removeLast(messages.count - count) }
            }
            deliver()
        }

        /// Whom a person sees hold something
        func holders(_ viewer: Int?) -> [String] {
            (viewer.map { followers[$0].others } ?? owner.others).filter { !$0.activity.held.isEmpty }.map(\.name)
        }
        func canChange(_ viewer: Int?, _ commands: [EditCommand]) -> Bool {
            ElementHolds.error(for: commands, people: viewer.map { followers[$0].others } ?? owner.others, in: document) == nil
        }
    }

    private func people(_ names: String..., mayEdit: Bool = true) throws -> People {
        People(try OutlineXMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace), names, mayEdit: mayEdit)
    }

    func testNamesColorsAndSelections() throws {
        let people = try people("Ann", "Bob\u{202E}\nX")
        people.owner.own.selection = ["a"]
        people.followers[0].own.selection = ["b", "g"]
        people.settle()
        XCTAssertEqual(people.owner.others.map(\.color), [1, 2])
        XCTAssertEqual(people.owner.others.first?.activity.selection, ["b", "g"])
        XCTAssertEqual(people.followers.map(\.color), [1, 2])
        XCTAssertEqual(people.followers[0].others.map(\.name), ["Owner", "Bob X"])
        XCTAssertEqual(people.followers[1].others.map(\.name), ["Owner", "Ann"])
        XCTAssertEqual(people.followers[1].others.map(\.activity.selection), [["a"], ["b", "g"]])
        // The color of someone who left can be used again, and the others keep theirs
        people.owner.remove("0")
        people.add("Cat")
        people.settle()
        XCTAssertEqual(people.owner.others.map(\.name), ["Cat", "Bob\u{202E}\nX"])
        XCTAssertEqual(people.followers[1].others.map(\.color), [0, 1])

        people.followers[2].own.selection = (0..<5000).map(String.init)
        people.settle()
        XCTAssertEqual(people.followers[1].others.last?.activity.selection.count, SharedActivity.largestCount)
    }

    func testHoldsOfTheFirstOne() throws {
        let people = try people("Ann", "Bob")
        people.settle()
        // Both begin before they know of each other
        people.followers[0].own.held = ["g"]
        people.followers[1].own.held = ["c"]
        people.settle()
        XCTAssertEqual([people.holders(nil), people.holders(0), people.holders(1)], [["Ann"], [], ["Ann"]])
        XCTAssertTrue(people.canChange(0, [change("c", "r", "1")]))
        XCTAssertFalse(people.canChange(1, [change("c", "r", "1")]))
        XCTAssertFalse(people.canChange(nil, [change("g", "x", "1")]))

        // Ann is done. The drag of Bob still does not count, but the next one does.
        people.followers[0].own.held = []
        people.settle()
        people.check()
        XCTAssertEqual(people.holders(nil), [])
        people.followers[1].own.held = []
        people.settle()
        people.followers[1].own.held = ["c"]
        people.settle()
        XCTAssertEqual([people.holders(nil), people.holders(0), people.holders(1)], [["Bob"], ["Bob"], []])

        // The owner was first
        people.owner.own.held = ["a"]
        people.followers[0].own.held = ["a"]
        people.settle()
        XCTAssertEqual([people.holders(nil), people.holders(0), people.holders(1)], [["Bob"], ["Owner", "Bob"], ["Owner"]])
    }

    func testPointers() throws {
        let people = try people("Ann", "Bob"), place = SharedPoint(x: 1.25, y: -3e-7)
        people.settle()
        people.followers[0].ownPointer = place
        people.owner.ownPointer = SharedPoint(x: 7, y: 8)
        people.settle()
        XCTAssertEqual(people.owner.pointers, ["0": place])
        XCTAssertEqual(people.followers[0].pointers, [SharedPerson.ownerID: SharedPoint(x: 7, y: 8)])
        XCTAssertEqual(people.followers[1].pointers, ["0": place, SharedPerson.ownerID: SharedPoint(x: 7, y: 8)])
        // Off the canvas, and the message is lost
        people.followers[0].ownPointer = nil
        people.followers[0].flush()
        people.lose()
        people.settle()
        XCTAssertEqual(people.owner.pointers.count, 1)
        people.check()
        people.settle()
        XCTAssertEqual(people.owner.pointers, [:])
        XCTAssertEqual(people.followers[1].pointers.count, 1)
        // The connection is lost, and then someone leaves
        people.followers[0].ownPointer = place
        people.followers[1].ownPointer = place
        people.settle()
        for _ in 0..<SharedPeople.checksOfSilence { people.owner.check(); people.lose() }
        XCTAssertEqual(people.owner.pointers, [:])
        people.check()
        people.settle()
        XCTAssertEqual(people.owner.pointers.count, 2)
        people.owner.remove("1")
        XCTAssertEqual(people.owner.pointers, ["0": place])
    }

    /// Two people can drag different points of the same path.
    func testHoldsOfPoints() throws {
        let document = try OutlineXMLDocument(xmlString: Self.withPoints), people = People(document, ["Ann", "Bob"])
        people.settle()
        func hold(_ person: Int, _ parts: Set<String>) {
            people.followers[person].own.held = ["p"]
            people.followers[person].own.heldParts = ["p": HeldParts(attribute: "d", parts: parts)]
        }
        func path(_ point: Int) -> EditCommand {
            var points = Array(repeating: 0, count: 6)
            points[point] = 9
            return change("p", "d", numbers(points, "d"))
        }
        hold(0, ["1"])
        hold(1, ["2", "3"])
        people.settle()
        XCTAssertEqual([people.holders(nil), people.holders(0), people.holders(1)], [["Ann", "Bob"], ["Bob"], ["Ann"]])
        XCTAssertEqual((0..<6).map { people.canChange(nil, [path($0)]) }, [true, false, false, false, true, true])
        XCTAssertEqual((0..<4).map { people.canChange(1, [path($0)]) }, [true, false, true, true])
        for command in [change("p", "d", "M0 0"), change("p", "d", nil), change("p", "fill", "red"), .remove(node: .element("p")),
                        .remove(node: .element("root")), .move(node: .element("p"), to: EditPlace(parent: "root", index: 2))] {
            XCTAssertFalse(people.canChange(nil, [command]), "\(command)")
        }
        XCTAssertTrue(people.canChange(nil, [change("q", "points", "0 0")]))

        // The drag of Bob comes to the point that Ann holds
        hold(1, ["1", "2", "3"])
        people.settle()
        XCTAssertEqual(people.holders(nil), ["Ann"])
        // Ann holds the whole path
        people.followers[1].own = SharedActivity()
        people.followers[0].own.heldParts = nil
        people.settle()
        hold(1, ["4"])
        people.settle()
        XCTAssertEqual(people.holders(nil), ["Ann"])
        XCTAssertFalse(people.canChange(nil, [path(5)]))
        // The owner holds what is around it
        people.followers[0].own = SharedActivity()
        people.followers[1].own = SharedActivity()
        people.owner.own.held = ["root"]
        people.settle()
        hold(1, ["4"])
        people.settle()
        XCTAssertEqual(people.holders(nil), [])
        XCTAssertFalse(people.canChange(1, [path(4)]))
    }

    func testDraggedElements() throws {
        let document = try OutlineXMLDocument(xmlString: Self.withPoints)
        var dragged = DraggedElements()
        func drag(_ points: [Int]) throws {
            let command = change("p", "d", numbers(points, "d"))
            dragged.add([command], in: document)
            _ = try command.apply(to: document)
        }
        try drag([0, 5, 0, 0, 0, 0])
        XCTAssertEqual(dragged.parts, ["p": HeldParts(attribute: "d", parts: ["1"])])
        try drag([0, 6, 7, 0, 0, 0])
        XCTAssertEqual(dragged.parts, ["p": HeldParts(attribute: "d", parts: ["1", "2"])])
        try drag([0, 6, 7, 0, 0])
        XCTAssertEqual(dragged.parts, [:])
        try drag([0, 6, 8, 0, 0])
        XCTAssertEqual(dragged.parts, [:], "still the whole path")
        XCTAssertEqual(dragged.elements, ["p"])
        dragged.add([change("q", "points", numbers([1, 0, 0, 0, 0, 0], "points")), change("q", "x", "1"), change("r", "y", "1")], in: document)
        XCTAssertEqual(dragged.parts, [:])
        XCTAssertEqual(dragged.elements, ["p", "q", "r"])
    }

    /// The first edit of a drag can be on its way when someone else begins to drag the same element.
    func testRefusesEditsOfWhatOthersHold() throws {
        let network = Network(try OutlineXMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace), followers: 2)
        network.settle()
        let people = SharedPeopleOwner(name: "Owner") { network.owner.document }
        for id in ["0", "1"] { people.add(id, name: "Ann\(id)", mayEdit: true) }
        network.owner.reasonToRefuse = { people.reasonToRefuse($0, from: $1) }
        people.own.held = ["a"]
        people.receive(.activity(number: 1, SharedActivity(held: ["b"])), from: "0")

        network.edit(0, [change("a", "x", "5")])
        network.edit(1, [change("b", "x", "6")])
        network.followers[0].follower.flush()
        network.edit(1, [change("a", "x", "7")])
        network.settle()
        network.edit(2, [change("b", "x", "8")])
        network.followers[1].follower.flush()
        network.edit(2, [change("c", "r", "9")])
        network.settle()
        try checkSame(network)
        let text = try XCTUnwrap(network.owner.document.rootElement()).children?.prefix(3).map(\.xmlString).joined().replacingOccurrences(of: "macsvgid=", with: "")
        XCTAssertEqual(text, "<rect \"a\" x=\"5\"></rect><rect \"b\" x=\"6\"></rect><g \"g\"><circle \"c\" r=\"9\"></circle></g>")
        XCTAssertEqual(network.apps[1].refused, ["Owner is changing <rect> now. Try again in a moment."])
        XCTAssertEqual(network.apps[2].refused, ["Ann0 is changing <rect> now. Try again in a moment."])
        XCTAssertEqual(network.copies, 2)
    }

    func testHoldsEnd() throws {
        let people = try people("Ann", "Bob")
        func hold() {
            people.followers[0].own = SharedActivity(selection: ["a"], held: ["a"])
            people.settle()
            XCTAssertEqual([people.holders(nil), people.holders(1)], [["Ann"], ["Ann"]])
        }
        hold()
        // Ann is silent. Bob sees it when the owner does.
        for _ in 1...5 { people.check(silent: [0]) }
        XCTAssertEqual(people.holders(1), ["Ann"])
        people.check(silent: [0])
        XCTAssertEqual([people.holders(nil), people.holders(1)], [[], []])
        XCTAssertEqual(people.owner.others.first?.activity, SharedActivity())
        people.check()      // back again, and still dragging
        people.settle()
        XCTAssertEqual([people.holders(nil), people.holders(1)], [["Ann"], ["Ann"]])

        // The owner is silent
        for _ in 1...6 { people.followers[1].check() }
        people.lose()
        XCTAssertEqual(people.holders(1), [])
        people.check()
        XCTAssertEqual(people.holders(1), ["Ann"])

        people.owner.setMayEdit(false, for: "0")
        people.settle()
        people.check()
        XCTAssertEqual([people.holders(nil), people.holders(1)], [[], []])
        people.owner.setMayEdit(true, for: "0")
        people.check()
        people.settle()
        XCTAssertEqual(people.holders(1), ["Ann"])
        people.owner.remove("0")
        people.settle()
        XCTAssertEqual(people.holders(1), [])

        let viewers = try self.people("Ann", mayEdit: false)
        viewers.followers[0].own.held = ["a"]
        viewers.settle()
        XCTAssertEqual(viewers.holders(nil), [])
    }

    func testWhatAHoldStops() throws {
        let document = try OutlineXMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace)
        func isPossible(_ command: EditCommand, held: String...) -> Bool {
            let person = SharedPerson(id: "0", name: "Ann", color: 1, activity: SharedActivity(held: held))
            return ElementHolds.error(for: [command], people: [person], in: document) == nil
        }
        let textInT = EditNodeReference.child(EditPlace(parent: "t", index: 0))
        XCTAssertFalse(isPossible(change("a", "y", "1"), held: "a"))
        XCTAssertFalse(isPossible(.setName(element: "c", name: "ellipse"), held: "g"))
        XCTAssertFalse(isPossible(.setText(node: textInT, text: "x"), held: "t"))
        XCTAssertFalse(isPossible(.remove(node: textInT), held: "t"))
        XCTAssertFalse(isPossible(remove("g"), held: "c"))
        XCTAssertFalse(isPossible(move("g", "root", 0), held: "c"))
        XCTAssertFalse(isPossible(rect("n", "g", 0), held: "g"))
        XCTAssertFalse(isPossible(move("a", "g", 0), held: "g"))
        // Around the element, beside it, or elsewhere
        XCTAssertTrue(isPossible(change("g", "fill", "red"), held: "c"))
        XCTAssertTrue(isPossible(rect("n", "g", 0), held: "c"))
        XCTAssertTrue(isPossible(remove("a"), held: "b", "gone"))
        XCTAssertTrue(isPossible(.remove(node: textInT), held: "ts"))
        XCTAssertTrue(isPossible(change("a", "y", "1")))

        let ann = SharedPerson(id: "0", name: "Ann", color: 1, activity: SharedActivity(held: ["a"]))
        XCTAssertEqual(ElementHolds.error(for: [change("a", "y", "1")], people: [ann], in: document)?.localizedDescription,
                       "Ann is changing <rect> now. Try again in a moment.")
        XCTAssertEqual(ElementHolds.outermost(["g", "c", "a", "gone", "ts"], in: document), ["g", "a", "ts"])
        XCTAssertEqual(ElementHolds.limited(["c", "a"], in: document), ["a", "c"])
        let many = try OutlineXMLDocument(xmlString: "<svg macsvgid=\"r\"><g macsvgid=\"g\">" + (0..<300).map { "<a macsvgid=\"a\($0)\"/>" }.joined() + "</g></svg>")
        XCTAssertEqual(ElementHolds.limited(Set((0..<300).map { "a\($0)" }), in: many), ["g"])
    }

    /// Adding a shape must not make the page load again only because of an own drag, or the other way round.
    func testIndependentEditsAreShownAlone() throws {
        let network = try checkBoth(owner: [rect("n", "root", 0)], follower: [change("a", "x", "3")], added("n") + "<rect \"a\" x=\"3\"></rect>" + b + g + t)
        XCTAssertEqual(network.apps[1].changes.map(\.count), [1])
        let other = try checkBoth(owner: [change("a", "x", "3")], follower: [remove("b")], "<rect \"a\" x=\"3\"></rect>" + g + t)
        XCTAssertEqual(other.apps[1].changes, [[change("a", "x", "3")]])
    }

    // MARK: - drags

    func testDragIsSmall() throws {
        let network = Network(try Commands.document(), followers: 1)
        network.settle()
        let before = network.sizes.count, step = network.owner.step
        for index in [0, 1] {
            for x in 1...50 { XCTAssertTrue(network.edit(index, [change("r", "x", "\(x)"), change("r", "rx", "\(x)")])) }
            network.run()
            network.run()
        }
        XCTAssertEqual(network.owner.step, step + 2)
        XCTAssertEqual(network.sizes.count, before + 3)     // the edit of the owner, the one of the follower, and its confirmation
        XCTAssertLessThan(network.sizes[before...].max()!, 400)
        network.settle()
        try checkSame(network)
        network.undo(1)
        network.settle()
        try checkSame(network)
    }

    func testOthersWaitDuringDrag() throws {
        for busy in [0, 1] {
            let network = Network(try Commands.document(), followers: 1)
            network.settle()
            network.apps[busy].sharedDocumentIsBusy = true
            network.edit(1 - busy, [change("r", "x", "7")])
            for number in 1...9 { network.run(checks: number.isMultiple(of: 3)) }
            XCTAssertEqual(network.documents[busy]?.elements(withIDs: ["r"])["r"]?.attributeValue("x"), "7")

            network.edit(1 - busy, [rect("n", "root", 0)])
            network.edit(1 - busy, [change("r", "x", "8")])
            network.edit(busy, [change("r", "y", "9")])
            for number in 1...30 { network.run(checks: number.isMultiple(of: 3)) }
            XCTAssertNil(network.documents[busy]?.elements(withIDs: ["n"])["n"])
            XCTAssertEqual(network.documents[busy]?.elements(withIDs: ["r"])["r"]?.attributeValue("x"), "7")
            // The own drag goes on everywhere
            XCTAssertEqual(network.documents[1 - busy]?.elements(withIDs: ["r"])["r"]?.attributeValue("y"), "9")

            network.apps[busy].sharedDocumentIsBusy = false
            network.settle()
            try checkSame(network)
            XCTAssertNotNil(network.documents[busy]?.elements(withIDs: ["n"])["n"])
            XCTAssertEqual(network.copies, 1)
        }
    }

    func testEditsWaitUntilOwnerIsProtected() throws {
        let network = Network(try Commands.document(), followers: 1)
        network.settle()
        network.ownerApp.sharedDocumentTakesEdits = false
        network.edit(1, [change("r", "onclick", "a()")])
        network.edit(0, [change("r", "y", "9")])
        network.settle()
        XCTAssertNil(network.owner.document.elements(withIDs: ["r"])["r"]?.attributeValue("onclick"))
        XCTAssertEqual(network.documents[1]?.elements(withIDs: ["r"])["r"]?.attributeValue("y"), "9")
        network.ownerApp.sharedDocumentTakesEdits = true
        network.settle()
        XCTAssertEqual(network.owner.document.elements(withIDs: ["r"])["r"]?.attributeValue("onclick"), "a()")
        try checkSame(network)
        XCTAssertEqual(network.apps[1].refused, [])
    }

    // MARK: - people

    func testViewOnly() throws {
        let network = Network(try Commands.document(), followers: 2, mayEdit: false)
        network.settle()
        let before = Commands.text(network.owner.document)
        network.edit(1, [change("r", "x", "7")])
        network.edit(1, [remove("g")])
        network.settle()
        try checkSame(network)
        XCTAssertEqual(Commands.text(network.owner.document), before)
        XCTAssertFalse(network.apps[1].refused.isEmpty)
        XCTAssertEqual(network.copies, 2)
        network.edit(0, [change("r", "x", "8")])
        network.settle()
        try checkSame(network)
    }

    func testJoinLaterAndLeave() throws {
        let network = Network(try Commands.document(), followers: 1)
        network.settle()
        network.edit(0, [change("r", "x", "7")])
        network.edit(1, [change("r", "y", "7")])
        network.run()
        network.addFollower()
        network.edit(1, [remove("i")])
        network.settle()
        try checkSame(network)
        network.owner.remove("0")
        network.edit(1, [change("r", "x", "1")])
        network.edit(2, [change("r", "x", "2")])
        for number in 1...30 { network.run(checks: number.isMultiple(of: 3)) }
        XCTAssertEqual(network.owner.document.elements(withIDs: ["r"])["r"]?.attributeValue("x"), "2")
        XCTAssertEqual(network.documents[1]?.elements(withIDs: ["r"])["r"]?.attributeValue("x"), "1")
    }

    func testReplacedDocument() throws {
        let network = Network(try Commands.document(), followers: 2)
        network.settle()
        network.edit(1, [change("r", "x", "7")])
        let other = try OutlineXMLDocument(xmlString: Self.shared, options: .nodePreserveWhitespace)
        network.owner.didReplaceDocument(by: other)
        network.ownerApp.shown = other.copy() as? XMLDocument
        network.settle()
        try checkSame(network)
        XCTAssertNotNil(network.documents[2]?.elements(withIDs: ["ts"])["ts"])
    }

    /// Someone needs a new copy while steps wait for the end of a drag. The owner knows that these have arrived.
    func testCopyWhileStepsWait() throws {
        let network = Network(try OutlineXMLDocument(xmlString: Self.shared), followers: 1)
        network.settle()
        let app = network.followers[0].app, follower = network.followers[0].follower
        app.sharedDocumentIsBusy = true
        network.edit(0, [.remove(node: .element("a"))])
        for _ in 1...6 { network.run(checks: true) }
        XCTAssertLessThan(follower.step, network.owner.step)
        // An answer that cannot be right makes it ask for a copy
        follower.receive(.step(SharingStep(number: follower.step + 1, kind: .own(edit: 99))))
        app.sharedDocumentIsBusy = false
        network.settle()
        try checkSame(network)
        XCTAssertEqual(network.copies, 2)
    }

    /// Something changes a copy without a command: the fingerprint finds that.
    func testDifferentCopyIsReplaced() throws {
        let network = Network(try Commands.document(), followers: 2)
        network.settle()
        network.documents[1]?.elements(withIDs: ["r"])["r"]?.attribute(forName: "x")?.stringValue = "wrong"
        network.settle()
        try checkSame(network)
        XCTAssertEqual(network.copies, 3)
    }

    /// A program that is not macSVG can send anything.
    func testWrongMessages() throws {
        let network = Network(try Commands.document(), followers: 1)
        network.settle()
        let before = Commands.text(network.owner.document)
        let bad: [EditCommand] = [remove("root"), change("r", "a b", "1"), change("r", "macsvgid", "1"), change("r", "x", "\u{1}"), rect("r", "root", 0),
                                  .insert(Commands.rect(nil), at: EditPlace(parent: "root", index: 0)), .setText(node: .child(EditPlace(parent: "t", index: -5)), text: ""),
                                  .insert(EditNode(.text("x")), at: EditPlace(parent: nil, index: 0)), .insert(Commands.rect("q"), at: EditPlace(parent: "r", index: -3)),
                                  .insert(Commands.rect("q"), at: EditPlace(parent: "r", index: 99)), .remove(node: .child(EditPlace(parent: "root", index: 999)))]
        var number = 0
        for command in bad {
            number += 1
            network.owner.receive(.edit(number: number, SharedEdit([PlacedCommand(command, in: try XMLDocument(xmlString: "<a/>"), index: nil)])), from: "0")
        }
        network.owner.receive(.have(step: 1_000_000, needsCopy: false), from: "0")
        network.owner.receive(.have(step: -7, needsCopy: true), from: "0")
        network.owner.receive(.edit(number: 1, SharedEdit([PlacedCommand(remove("r"), in: network.owner.document, index: nil)])), from: "stranger")
        XCTAssertEqual(Commands.text(network.owner.document), before)
        network.settle()
        XCTAssertEqual(Commands.text(network.owner.document), before)
    }

    // MARK: - complete copies

    func testDocumentCopy() throws {
        let texts = [
            EditCommandTests.sample,
            "<svg macsvgid=\"0\"/>",
            """
            <?xml version="1.0" encoding="UTF-8" standalone="no"?>
            <!DOCTYPE svg PUBLIC "-//W3C//DTD SVG 1.1//EN" "http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd" [ <!ENTITY ns "http://a.b"> ]>
            <!--before--><?pi q?><svg xmlns="http://www.w3.org/2000/svg" macsvgid="0" a="&ns;">&ns; <g macsvgid="1"> </g> <![CDATA[x<]]>y</svg><!--after-->
            """,
        ]
        for text in texts {
            let document = try Commands.document(text)
            // Two texts side by side
            _ = try EditCommand.insert(EditNode(.text("more")), at: EditPlace(parent: document.rootElement()?.identifier, index: 0)).apply(to: document)
            _ = try EditCommand.insert(EditNode(.text("text")), at: EditPlace(parent: document.rootElement()?.identifier, index: 0)).apply(to: document)
            let data = try JSONEncoder().encode(try DocumentCopy(document))
            let copy = try JSONDecoder().decode(DocumentCopy.self, from: data).makeDocument()
            XCTAssertEqual(Commands.text(copy), Commands.text(document))
            XCTAssertEqual(try nodes(copy), try nodes(document))
            XCTAssertEqual(copy.editFingerprint, document.editFingerprint)
            XCTAssertEqual(copy.isStandalone, document.isStandalone)
            XCTAssertEqual(copy.characterEncoding, document.characterEncoding)
            XCTAssertEqual(copy.dtd?.xmlString, document.dtd?.xmlString)
        }
    }

    func testFingerprint() throws {
        let document = try Commands.document()
        let before = document.editFingerprint
        for command: EditCommand in [change("r", "x", "9"), change("r", "x", nil), change("r", "new", ""), .setName(element: "r", name: "g"), remove("g"),
                                     rect("n", "root", 0), move("r", "root", 0), .insert(EditNode(.text("")), at: EditPlace(parent: "root", index: 0))] {
            let inverse = try command.apply(to: document)
            XCTAssertNotEqual(document.editFingerprint, before, "\(command)")
            _ = try inverse.apply(to: document)
            XCTAssertEqual(document.editFingerprint, before, "\(command)")
        }
    }

    /// The time matters, because both happen while people draw.
    func testLargeDocument() throws {
        let shapes = (0..<3000).map { "<rect macsvgid=\"m\($0)\" id=\"m\($0)\" x=\"\($0)\" y=\"\($0)\" width=\"3\" height=\"3\" fill=\"none\"/>" }.joined()
        let document = try Commands.document("<svg macsvgid=\"root\">\(shapes)</svg>")
        var start = Date()
        for _ in 1...10 { _ = document.editFingerprint }
        print("TIME fingerprint \(-start.timeIntervalSinceNow * 100) ms")
        start = Date()
        let copy = try DocumentCopy(document)
        let data = try JSONEncoder().encode(copy)
        print("TIME copy \(-start.timeIntervalSinceNow * 1000) ms, \(data.count) bytes")
        start = Date()
        _ = try JSONDecoder().decode(DocumentCopy.self, from: data).makeDocument()
        print("TIME read copy \(-start.timeIntervalSinceNow * 1000) ms")

        let network = Network(document, followers: 1)
        network.settle()
        start = Date()
        for x in 1...20 {
            network.edit(1, [change("m5", "x", "\(x)")])
            network.edit(0, [rect("n\(x)", "root", 0)])
            network.run()
        }
        print("TIME edits of two \(-start.timeIntervalSinceNow * 50) ms")
        network.settle()
        try checkSame(network)
    }
}
