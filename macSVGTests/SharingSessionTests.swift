//
//  SharingSessionTests.swift
//  macSVGTests
//

import Network
import XCTest

/// Real encrypted connections, but only inside this Mac.
@MainActor
final class SharingSessionTests: XCTestCase {
    private var host: SharingHost!
    private var guests: [SharingGuest] = []

    override func setUp() async throws {
        host = SharingHost(name: "Test \(UUID().uuidString.prefix(6))", isOnThisMacOnly: true)
        host.title = { "drawing.svg" }
        host.start()
        await wait("listening") { self.port != nil }
    }

    override func tearDown() async throws {
        guests.forEach { $0.leave() }
        guests = []
        host.end()
        host = nil
    }

    private var port: UInt16? { if case let .ready(port) = host.status { port } else { nil } }

    private func guest(_ name: String = "Guest", code: InvitationCode? = nil, port: UInt16? = nil) -> SharingGuest {
        let endpoint = SharingNetwork.endpoint(address: "127.0.0.1:\(port ?? self.port!)")!
        let guest = SharingGuest([endpoint], code: code ?? host.code, name: name, isOnThisMacOnly: true)
        guest.timeBetweenAttempts = 0.1
        guests.append(guest)
        guest.start()
        return guest
    }

    private func wait(_ what: String, seconds: Double = 10, line: UInt = #line, until isDone: () -> Bool) async {
        let end = Date(timeIntervalSinceNow: seconds)
        while !isDone() {
            if Date() > end { return XCTFail("Not \(what)", line: line) }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    private func joined(_ name: String = "Guest", mayEdit: Bool = true) async -> SharingGuest {
        let guest = guest(name)
        await wait("asking") { self.host.people.contains { $0.name == name && $0.state == .asking } }
        host.accept(host.people.last!.id, mayEdit: mayEdit)
        await wait("joined") { guest.status == .joined }
        return guest
    }

    private func reason(_ guest: SharingGuest) -> String? { if case let .ended(reason) = guest.status { reason } else { nil } }

    // MARK: - the code

    func testInvitationCode() {
        let codes = (0..<200).map { _ in InvitationCode() }
        XCTAssertEqual(Set(codes).count, 200)
        for code in codes {
            XCTAssertNotNil(code.text.wholeMatch(of: /([A-HJ-NP-Z2-9]{4}-){3}[A-HJ-NP-Z2-9]{4}/), code.text)
            XCTAssertEqual(InvitationCode(typed: code.text), code)
            XCTAssertEqual(InvitationCode(typed: " " + code.text.lowercased().replacing("-", with: " ") + "\n"), code)
        }
        for wrong in ["", "K7QF", "K7QF-2MXD-9TRA-HW3", "K7QF-2MXD-9TRA-HW3PP", "K7QF-2MXD-9TRA-HW30", "K7QF-2MXD-9TRA-HWÄP"] {
            XCTAssertNil(InvitationCode(typed: wrong), wrong)
        }
    }

    func testInvitationLinks() throws {
        let code = InvitationCode()
        for name in ["Ann's Mac", "Ä & B = 100% + C? #1 / “x”", "日本 🎨"] {
            let invitation = SharingInvitation(code: code, name: name, addresses: ["192.168.1.20:50123", "10.8.0.2:50123"])
            let link = invitation.url.absoluteString
            XCTAssertNotNil(link.wholeMatch(of: /macsvg:\/\/join\?[!-~]+/), link)
            XCTAssertFalse(link.contains("+"), link)
            XCTAssertEqual(SharingInvitation(link: link), invitation)
            XCTAssertEqual(SharingInvitation(link: "\n  \(link) "), invitation)
            XCTAssertEqual(invitation.endpoints(usesBonjour: true).count, 3)
            XCTAssertEqual(invitation.endpoints(usesBonjour: false).count, 2)
        }
        XCTAssertEqual(SharingInvitation(code: code, name: "x", addresses: (1...20).map { "10.0.0.\($0):5" }).addresses.count, 8)
        let query = "code=\(code.text)&name=Ann"
        XCTAssertNotNil(SharingInvitation(link: "MACSVG://JOIN?\(query)"))
        for wrong in ["", "macsvg:", "macsvg://join", "macsvg://join?name=Ann", "macsvg://join?code=\(code.text)", "https://join?\(query)",
                      "macsvg://other?\(query)", "macsvg://join?code=AAAA&name=Ann", "macsvg://join?\(query)&at=example.com:80",
                      "macsvg://join?\(query)&at=10.0.0.1", "macsvg://join?\(query)" + String(repeating: "&at=10.0.0.1:5", count: 9),
                      "macsvg://join?\(query)" + String(repeating: "a", count: 3000)] {
            XCTAssertNil(SharingInvitation(link: wrong), wrong)
        }
    }

    /// Only one of the addresses is right. Another one is a different host with a different code.
    func testSeveralAddresses() async {
        let other = SharingHost(name: "Other", isOnThisMacOnly: true)
        other.isAnnounced = false
        other.start()
        defer { other.end() }
        await wait("listening") { if case .ready = other.status { true } else { false } }
        guard case let .ready(otherPort) = other.status else { return }
        let addresses = ["127.0.0.1:1", "127.0.0.1:\(otherPort)", "127.0.0.1:\(port!)"]
        let invitation = SharingInvitation(code: host.code, name: host.name, addresses: addresses)
        for usesBonjour in [false, true] {
            let guest = SharingGuest(invitation.endpoints(usesBonjour: usesBonjour), code: host.code, name: "Ann", isOnThisMacOnly: true)
            guests.append(guest)
            guest.start()
            await wait("asking") { guest.status == .asking && self.host.people.count == 1 }
            host.accept(host.people[0].id, mayEdit: true)
            await wait("joined") { guest.status == .joined }
            try? await Task.sleep(for: .milliseconds(300))
            XCTAssertEqual(host.people.count, 1, "The other connections do not ask")
            guest.leave()
            await wait("gone") { self.host.people.isEmpty }
        }
        XCTAssertTrue(other.people.isEmpty)
        // None of them works
        let guest = SharingGuest(SharingInvitation(code: InvitationCode(), name: "x", addresses: addresses).endpoints(usesBonjour: false),
                                 code: InvitationCode(), name: "Ann", isOnThisMacOnly: true)
        guests.append(guest)
        guest.start()
        await wait("ended") { self.reason(guest) != nil }
        XCTAssertTrue(reason(guest)!.contains("code"), reason(guest)!)
    }

    func testAddresses() {
        for right in ["192.168.1.20:50123", " mac.local:80 ", "[fe80::1%en0]:50123"] { XCTAssertNotNil(SharingNetwork.endpoint(address: right), right) }
        for wrong in ["", "192.168.1.20", ":80", "a b:80", "host:0", "host:70000", "fe80::1:80"] { XCTAssertNil(SharingNetwork.endpoint(address: wrong), wrong) }
    }

    func testDisplayNames() {
        XCTAssertEqual(SharingNetwork.displayName("  Ann's\n\tMac \u{202E}x\u{0}"), "Ann's Mac x")
        XCTAssertEqual(SharingNetwork.displayName(" \n"), "Someone")
        XCTAssertEqual(SharingNetwork.displayName(String(repeating: "a", count: 5000)).count, 60)
        XCTAssertLessThanOrEqual(SharingNetwork.displayName("a" + String(repeating: "\u{301}", count: 5000)).unicodeScalars.count, 60)
    }

    // MARK: - joining

    func testJoiningNeedsTheOwner() async {
        var received: [SharingMessage] = [], didJoin = 0
        host.didReceive = { message, _ in received.append(message) }
        let guest = guest("Ann")
        guest.didJoin = { didJoin += 1 }
        await wait("asking") { self.host.people.first?.state == .asking && guest.status == .asking }
        XCTAssertEqual(host.people.first?.name, "Ann")
        XCTAssertEqual(guest.title, "", "The name of the document is not for everyone")
        // Nothing gets through before the owner has agreed
        host.send(.have(step: 1, needsCopy: false), to: host.people[0].id)
        guest.send(.have(step: 1, needsCopy: false))
        try? await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(guest.status, .asking)
        XCTAssertEqual(didJoin, 0)

        host.accept(host.people[0].id, mayEdit: false)
        await wait("joined") { guest.status == .joined }
        XCTAssertEqual(guest.title, "drawing.svg")
        XCTAssertFalse(guest.mayEdit)
        XCTAssertEqual(didJoin, 1)
        guest.send(.have(step: 7, needsCopy: true))
        await wait("received") { !received.isEmpty }
        XCTAssertEqual(received, [.have(step: 7, needsCopy: true)])
        var told: [Bool] = []
        guest.didChangeConnection = { told.append(guest.mayEdit) }
        host.setMayEdit(true, for: host.people[0].id)
        await wait("allowed to edit") { guest.mayEdit }
        host.setMayEdit(false, for: host.people[0].id)
        await wait("only allowed to view") { !guest.mayEdit }
        XCTAssertEqual(told, [true, false], "The window has to know at once")
    }

    func testWrongCodeNeverReachesTheOwner() async {
        var asked = 0
        host.didAsk = { _ in asked += 1 }
        let guest = guest(code: InvitationCode())
        await wait("refused") { self.reason(guest) != nil }
        XCTAssertTrue(reason(guest)!.contains("code"), reason(guest)!)
        XCTAssertEqual(asked, 0)
        XCTAssertTrue(host.people.isEmpty)
    }

    func testDecliningAndGivingUp() async {
        let ann = guest("Ann")
        await wait("asking") { self.host.people.count == 1 }
        host.decline(host.people[0].id)
        await wait("declined") { self.reason(ann)?.contains("declined") ?? false }
        XCTAssertTrue(host.people.isEmpty)
        let ben = guest("Ben")
        await wait("asking") { self.host.people.count == 1 }
        ben.leave()
        await wait("gone") { self.host.people.isEmpty }
    }

    func testNumberOfPeople() async {
        for number in 1...SharingHost.largestNumberOfPeople { _ = await joined("Guest \(number)") }
        let another = guest("Another")
        await wait("refused") { self.reason(another)?.contains("largest number") ?? false }
        XCTAssertEqual(host.people.count, SharingHost.largestNumberOfPeople)
    }

    func testNobodyThere() async {
        let guest = guest(port: 1)
        await wait("ended") { self.reason(guest) != nil }
        XCTAssertTrue(reason(guest)!.contains("reached"), reason(guest)!)
    }

    // MARK: - leaving

    func testRemovingMakesANewCode() async {
        let old = host.code
        let ann = await joined("Ann"), ben = await joined("Ben")
        host.remove(host.people.first { $0.name == "Ann" }!.id)
        await wait("removed") { self.reason(ann)?.contains("removed") ?? false }
        await wait("listening again") { self.port != nil }
        XCTAssertNotEqual(host.code, old)
        XCTAssertEqual(ben.status, .joined)
        let again = guest("Ann", code: old)
        await wait("refused") { self.reason(again)?.contains("code") ?? false }
        _ = await joined("Eva")
        XCTAssertEqual(host.people.map(\.name), ["Ben", "Eva"])
        XCTAssertEqual(ben.status, .joined)
    }

    func testEnding() async {
        let ann = await joined("Ann")
        let asking = guest("Ben")
        await wait("asking") { self.host.people.count == 2 }
        host.end()
        await wait("ended") { self.reason(ann)?.contains("stopped") ?? false }
        await wait("declined") { self.reason(asking) != nil }
        XCTAssertTrue(host.people.isEmpty)
    }

    func testLeaving() async {
        let ann = await joined("Ann")
        var left: [String] = []
        host.didLeave = { left.append($0.name) }
        ann.leave()
        await wait("gone") { left == ["Ann"] }
        XCTAssertTrue(host.people.isEmpty)
    }

    // MARK: - a network that is not reliable

    /// Passes bytes on between a guest and the host, until it is cut.
    private final class Wire: @unchecked Sendable {
        private let listener: NWListener
        private let queue = DispatchQueue(label: "wire")
        private var connections: [NWConnection] = []
        private var isCut = false
        private var isClosing = false
        private var closings = 0
        private var isFrozen = false, isFrozenToGuest = false
        /// Connections from before a freeze never work again.
        private var frozen: Set<ObjectIdentifier> = []
        private var bytes = Data()
        private let toGuestPerSecond: Int?

        init(to port: UInt16, toGuestPerSecond: Int? = nil) throws {
            self.toGuestPerSecond = toGuestPerSecond
            let parameters = NWParameters.tcp
            parameters.requiredInterfaceType = .loopback
            listener = try NWListener(using: parameters)
            listener.newConnectionHandler = { [unowned self] one in
                if isCut {
                    if !isClosing { return one.cancel() }
                    // Accepts it, and closes it in the regular way after the first bytes
                    closings += 1
                    one.start(queue: queue)
                    return one.receive(minimumIncompleteLength: 1, maximumLength: 1 << 16) { _, _, _, _ in
                        one.send(content: nil, contentContext: .finalMessage, completion: .contentProcessed { _ in one.cancel() })
                    }
                }
                let other = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
                connections += [one, other]
                one.start(queue: queue)
                other.start(queue: queue)
                pass(from: one, to: other, isToGuest: false)
                pass(from: other, to: one, isToGuest: true)
            }
        }

        func start() async -> UInt16 {
            listener.start(queue: queue)
            while (listener.port?.rawValue ?? 0) == 0 { try? await Task.sleep(for: .milliseconds(10)) }
            return listener.port!.rawValue
        }

        private func pass(from one: NWConnection, to other: NWConnection, isToGuest: Bool) {
            one.receive(minimumIncompleteLength: 1, maximumLength: 1 << 16) { [self] data, _, isComplete, error in
                if isFrozen || isToGuest && isFrozenToGuest { frozen.insert(ObjectIdentifier(one)) }
                if let data, !frozen.contains(ObjectIdentifier(one)) {
                    bytes.append(data)
                    other.send(content: data, completion: .idempotent)
                }
                if isComplete || error != nil {
                    if !isFrozen && !isFrozenToGuest { other.cancel() }
                    return
                }
                // Nothing else is read meanwhile, so the sender has to wait too
                let delay = isToGuest ? toGuestPerSecond.map { Double(data?.count ?? 0) / Double($0) } ?? 0 : 0
                if delay == 0 { return pass(from: one, to: other, isToGuest: isToGuest) }
                queue.asyncAfter(deadline: .now() + delay) { self.pass(from: one, to: other, isToGuest: isToGuest) }
            }
        }

        /// Loses everything without closing the connections.
        func freeze(_ isFrozen: Bool, onlyToGuest: Bool = false) {
            queue.sync {
                self.isFrozen = isFrozen && !onlyToGuest
                isFrozenToGuest = isFrozen
            }
        }

        var numberOfClosings: Int { queue.sync { closings } }

        func cut(_ isCut: Bool, isClosing: Bool = false) {
            queue.sync {
                self.isClosing = isClosing
                self.isCut = isCut
                if isCut {
                    connections.forEach { $0.forceCancel() }
                    connections = []
                }
            }
        }

        var sent: Data { queue.sync { bytes } }
        func stop() { cut(true); listener.cancel() }
    }

    /// A copy that takes much longer than the time between checks is sent once, and the edits made meanwhile arrive too.
    func testSlowConnection() async throws {
        let shapes = (0..<8000).map { "<rect macsvgid=\"r\($0)\" x=\"\($0)\" y=\"5\" width=\"10\" height=\"10\" style=\"fill:red;stroke:black\"/>" }.joined()
        let document = try XMLDocument(xmlString: "<svg macsvgid=\"root\">\(shapes)</svg>")
        let size = try JSONEncoder().encode(DocumentCopy(document)).count
        let wire = try Wire(to: port!, toGuestPerSecond: size / 9), wirePort = await wire.start()
        defer { wire.stop() }

        let owner = SharedDocumentOwner(document), follower = SharedDocumentFollower()
        var copiesSent = 0, copiesReceived = 0, changes = 0
        owner.send = { [host] message, name in
            if case .copy = message { copiesSent += 1 }
            MainActor.assumeIsolated { host!.send(message, to: name) }
        }
        host.didJoin = { owner.add($0.id, mayEdit: false) }
        host.didReceive = { owner.receive($0, from: $1) }
        let guest = guest("Ann", port: wirePort)
        guest.didChangeConnection = { changes += 1 }
        guest.didReceive = {
            if case .copy = $0 { copiesReceived += 1 }
            follower.receive($0)
        }
        follower.send = { [weak guest] message in MainActor.assumeIsolated { guest?.send(message) } }
        follower.isReceiving = { [weak guest] in MainActor.assumeIsolated { guest?.isReceivingLargeMessage ?? false } }
        await wait("asking") { self.host.people.count == 1 }
        host.accept(host.people[0].id, mayEdit: false)
        await wait("joined") { guest.status == .joined }

        let start = Date()
        var turn = 0, arrival: TimeInterval?
        while Date().timeIntervalSince(start) < 40, arrival == nil || Date().timeIntervalSince(start) < arrival! + 5 {
            turn += 1
            if turn.isMultiple(of: 10), arrival == nil {
                let command = EditCommand.setAttribute(element: "r7", name: "x", value: "\(turn)", position: nil)
                var placed: [PlacedCommand] = []
                _ = try EditCommand.apply([command], to: document) { placed.append(PlacedCommand(sharing: $0, in: document, index: $1)) }
                owner.didEdit(placed)
            }
            if turn.isMultiple(of: 20) { owner.check(); follower.check() } else { owner.flush(); follower.flush() }
            if arrival == nil, follower.document != nil { arrival = Date().timeIntervalSince(start) }
            try await Task.sleep(for: .milliseconds(50))
        }
        print("TIME slow copy of \(size) bytes: \(arrival ?? -1) s, sent \(copiesSent), received \(copiesReceived)")
        XCTAssertGreaterThan(arrival ?? 0, 6, "Slow enough to be a test")
        XCTAssertEqual([copiesSent, copiesReceived, changes], [1, 1, 0])
        XCTAssertEqual(follower.document?.editFingerprint, document.editFingerprint)
    }

    func testTooLargeDocument() async throws {
        let ann = await joined("Ann"), ben = await joined("Ben")
        let document = try XMLDocument(xmlString: "<svg macsvgid=\"root\"/>")
        document.rootElement()!.setAttributesWith(["d": String(repeating: "M", count: SharingConnection.largestMessage)])
        host.send(.copy(try DocumentCopy(document), step: 0, lastEdit: 0), to: host.people[0].id)
        await wait("told", seconds: 30) { self.reason(ann) == "The document is too large to share." }
        XCTAssertEqual(host.people.map(\.name), ["Ben"])
        XCTAssertEqual(host.problem, "The document is too large for “Ann” to receive it.")
        XCTAssertEqual(ben.status, .joined)
        _ = guest("Eve")
        await wait("asking") { self.host.people.count == 2 }
        XCTAssertNil(host.problem, "Not forever")
    }

    func testReturningAfterALostConnection() async throws {
        let wire = try Wire(to: port!), wirePort = await wire.start()
        defer { wire.stop() }
        var asked = 0, joins = 0, left = 0, received: [SharingMessage] = []
        host.didAsk = { _ in asked += 1 }
        host.didJoin = { _ in joins += 1 }
        host.didLeave = { _ in left += 1 }
        host.didReceive = { message, _ in received.append(message) }
        let guest = guest("Ann", port: wirePort)
        await wait("asking") { asked == 1 }
        let id = host.people[0].id
        host.accept(id, mayEdit: true)
        await wait("joined") { guest.status == .joined }

        wire.cut(true)
        await wait("lost") { guest.status == .returning && self.host.people.first?.state == .away }
        try await Task.sleep(for: .milliseconds(300))
        wire.cut(false)
        await wait("back") { guest.status == .joined && self.host.people.first?.state == .joined }
        XCTAssertEqual([asked, joins, left], [1, 1, 0], "The owner is not asked again")
        XCTAssertEqual(host.people.map(\.id), [id])
        guest.send(.have(step: 3, needsCopy: false))
        await wait("received") { received == [.have(step: 3, needsCopy: false)] }

        // Someone who sees all of it learns nothing
        for text in ["Ann", "drawing.svg", host.code.text] { XCTAssertNil(wire.sent.range(of: Data(text.utf8)), text) }

        // A new code reaches those who are there, so they can come back too
        host.makeNewCode()
        await wait("listening again") { self.port != nil }
        try await Task.sleep(for: .milliseconds(200))
        wire.cut(true)
        await wait("lost again") { guest.status == .returning }
        wire.cut(false)
        await wait("back again") { guest.status == .joined }
        XCTAssertEqual([asked, joins, left], [1, 1, 0])
    }

    /// The other Mac does not answer anymore, but TCP does not say so.
    func testSilentConnection() async throws {
        let wire = try Wire(to: port!), wirePort = await wire.start()
        defer { wire.stop() }
        var asked = 0, received: [SharingMessage] = [], changes: [SharingGuest.Status] = []
        host.didAsk = { _ in asked += 1 }
        host.didReceive = { message, _ in received.append(message) }
        let guest = guest("Ann", port: wirePort)
        guest.didChangeConnection = { [unowned guest] in changes.append(guest.status) }
        await wait("asking") { asked == 1 }
        // Waiting for the owner takes a while, and is not a lost connection
        try await Task.sleep(for: .seconds(7))
        XCTAssertEqual(guest.status, .asking)
        host.accept(host.people[0].id, mayEdit: true)
        await wait("joined") { guest.status == .joined }
        // Nobody has anything to say
        try await Task.sleep(for: .seconds(9))
        XCTAssertEqual(changes, [])
        XCTAssertEqual(host.people[0].state, .joined)

        wire.freeze(true)
        let start = Date()
        await wait("noticed") { guest.status == .returning && self.host.people[0].state == .away }
        XCTAssertLessThan(Date().timeIntervalSince(start), 9)
        wire.freeze(false)
        await wait("back", seconds: 8) { guest.status == .joined && self.host.people[0].state == .joined }
        guest.send(.have(step: 3, needsCopy: false))
        await wait("received") { received == [.have(step: 3, needsCopy: false)] }
        XCTAssertEqual(changes, [.returning, .joined])
        XCTAssertEqual(asked, 1)
        XCTAssertEqual(host.people.count, 1)
    }

    /// Only the guest notices, and comes back before the host knows.
    func testReturningEarly() async throws {
        let wire = try Wire(to: port!), wirePort = await wire.start()
        defer { wire.stop() }
        var left = 0
        host.didLeave = { _ in left += 1 }
        let guest = guest("Ann", port: wirePort)
        await wait("asking") { self.host.people.count == 1 }
        host.accept(host.people[0].id, mayEdit: true)
        await wait("joined") { guest.status == .joined }
        // The host still hears something for a while, so the guest is the first to notice
        wire.freeze(true, onlyToGuest: true)
        try await Task.sleep(for: .seconds(3))
        wire.freeze(true)
        await wait("noticed") { guest.status == .returning }
        XCTAssertEqual(host.people[0].state, .joined)
        wire.freeze(false)
        await wait("back") { guest.status == .joined }
        try await Task.sleep(for: .seconds(8))
        XCTAssertEqual(guest.status, .joined, "The end of the old connection does not matter")
        XCTAssertEqual(host.people.map(\.state), [.joined])
        XCTAssertEqual(left, 0)
    }

    /// A router accepts connections although the Mac behind it is not there. That is not a wrong code, which would
    /// make the next attempts rare.
    func testReturningWhileARouterClosesConnections() async throws {
        let wire = try Wire(to: port!), wirePort = await wire.start()
        defer { wire.stop() }
        let guest = guest("Ann", port: wirePort)
        await wait("asking") { self.host.people.count == 1 }
        host.accept(host.people[0].id, mayEdit: true)
        await wait("joined") { guest.status == .joined }
        wire.cut(true, isClosing: true)
        await wait("many attempts") { wire.numberOfClosings >= 8 }
        XCTAssertEqual(guest.status, .returning)
        wire.cut(false)
        await wait("back", seconds: 3) { guest.status == .joined }

        // Someone new does not hear that the code is wrong for sure
        wire.cut(true, isClosing: true)
        let new = self.guest("Ben", port: wirePort)
        await wait("told") { self.reason(new)?.contains("closed the connection") ?? false }
    }

    /// The one who is away does not know the new code. The ticket is enough, but not a wrong one.
    func testReturningAfterANewCode() async throws {
        let wire = try Wire(to: port!), wirePort = await wire.start()
        defer { wire.stop() }
        let guest = guest("Ann", port: wirePort)
        await wait("asking") { self.host.people.count == 1 }
        host.accept(host.people[0].id, mayEdit: true)
        await wait("joined") { guest.status == .joined }
        let ben = await joined("Ben")
        wire.cut(true)
        await wait("away") { guest.status == .returning && self.host.people[0].state == .away }
        for _ in 1...2 {
            host.makeNewCode()
            await wait("listening again") { self.port != nil }
        }
        wire.cut(false)
        await wait("back") { guest.status == .joined && self.host.people[0].state == .joined }
        XCTAssertEqual(ben.status, .joined)

        // It has the new code now
        wire.cut(true)
        await wait("away again") { guest.status == .returning }
        wire.cut(false)
        await wait("back again") { guest.status == .joined }

        let other = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port!)!,
                                 using: SharingNetwork.parameters(ticket: Data(count: 32), isOnThisMacOnly: true))
        var isRefused = false
        other.stateUpdateHandler = { state in
            switch state {
            case .waiting, .failed: isRefused = true
            case .ready: XCTFail("A wrong ticket is not a key")
            default: break
            }
        }
        other.start(queue: .main)
        await wait("refused") { isRefused }
        other.cancel()
    }

    func testNotReturning() async throws {
        let wire = try Wire(to: port!), wirePort = await wire.start()
        defer { wire.stop() }
        var left = 0
        host.didLeave = { _ in left += 1 }
        host.timeToReturn = 0.5
        let guest = guest("Ann", port: wirePort)
        guest.timeToReturn = 0.5
        await wait("asking") { self.host.people.count == 1 }
        host.accept(host.people[0].id, mayEdit: true)
        await wait("joined") { guest.status == .joined }
        wire.cut(true)
        await wait("ended") { self.reason(guest)?.contains("lost") ?? false }
        await wait("gone") { left == 1 && self.host.people.isEmpty }
    }

    /// The time to return begins again with each loss.
    func testLosingTwice() async throws {
        let wire = try Wire(to: port!), wirePort = await wire.start()
        defer { wire.stop() }
        var left = 0
        host.didLeave = { _ in left += 1 }
        host.timeToReturn = 4
        let guest = guest("Ann", port: wirePort)
        guest.timeBetweenAttempts = 0.1
        await wait("asking") { self.host.people.count == 1 }
        host.accept(host.people[0].id, mayEdit: true)
        await wait("joined") { guest.status == .joined }
        wire.cut(true)
        await wait("away") { self.host.people[0].state == .away }
        wire.cut(false)
        await wait("back") { guest.status == .joined && self.host.people[0].state == .joined }
        try await Task.sleep(for: .seconds(2))
        wire.cut(true)
        await wait("away again") { self.host.people[0].state == .away }
        // After the end of the time of the first loss, but not of the second one
        try await Task.sleep(for: .seconds(2.7))
        XCTAssertEqual(host.people.map(\.state), [.away])
        wire.cut(false)
        await wait("back again") { guest.status == .joined }
        XCTAssertEqual(left, 0)
    }

    // MARK: - people who send something else

    /// Has the code, but is not macSVG
    private func stranger(_ send: @escaping (NWConnection) -> Void) -> NWConnection {
        let connection = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port!)!,
                                      using: SharingNetwork.parameters(code: host.code, isOnThisMacOnly: true))
        connection.stateUpdateHandler = { if case .ready = $0 { send(connection) } }
        connection.start(queue: .main)
        return connection
    }

    private func frame(_ body: Data) -> Data { withUnsafeBytes(of: UInt32(body.count).bigEndian) { Data($0) } + body }

    func testWrongRequests() async {
        var asked = 0
        host.didAsk = { _ in asked += 1 }
        let request = try! JSONEncoder().encode(SharingRequest(name: "Ann"))
        let messages = [Data("GET / HTTP/1.1\r\n\r\n".utf8), Data(count: 8), frame(Data("{}".utf8)), frame(Data(count: 5000)),
                        frame(request.dropLast()), Data([0xFF, 0xFF, 0xFF, 0xFF])]
        for message in messages {
            var isClosed = false
            let connection = stranger { connection in
                connection.send(content: message, completion: .idempotent)
                func read() {
                    connection.receive(minimumIncompleteLength: 1, maximumLength: 100) { data, _, isComplete, error in
                        if isComplete || error != nil { isClosed = true } else { read() }
                    }
                }
                read()
            }
            await wait("closed") { isClosed }
            connection.cancel()
        }
        XCTAssertEqual(asked, 0)
        _ = await joined("Ann")
    }

    func testOtherFormat() async throws {
        var answer: SharingAnswer?
        let frame = frame(try JSONEncoder().encode(SharingRequest(format: 99, name: "Ann")))
        let connection = stranger { connection in
            connection.send(content: frame, completion: .idempotent)
            connection.receive(minimumIncompleteLength: 20, maximumLength: 1000) { data, _, _, _ in
                answer = data.flatMap { try? JSONDecoder().decode(SharingAnswer.self, from: $0.dropFirst(4)) }
            }
        }
        await wait("answered") { answer != nil }
        XCTAssertEqual(answer?.result, "otherFormat")
        XCTAssertEqual(answer?.format, SharingRequest.currentFormat)
        XCTAssertNil(answer?.title)
        connection.cancel()
    }

    func testMessagesBeforeTheAnswer() async throws {
        let request = frame(try JSONEncoder().encode(SharingRequest(name: "Ann")))
        let edit = frame(try JSONEncoder().encode(SharingPacket.message(.edit(number: 1, SharedEdit()))))
        var received = 0
        host.didReceive = { _, _ in received += 1 }
        let connection = stranger { $0.send(content: request + edit, completion: .idempotent) }
        await wait("removed", seconds: 3) { self.host.people.isEmpty }
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(host.people.isEmpty)
        XCTAssertEqual(received, 0)
        connection.cancel()
    }

    /// Someone may not take the place of another by guessing.
    func testWrongTicket() async throws {
        _ = await joined("Ann")
        let guestRequest = frame(try JSONEncoder().encode(SharingRequest(name: "Ann", ticket: Data(count: 32))))
        var answer: SharingAnswer?
        let connection = stranger { connection in
            connection.send(content: guestRequest, completion: .idempotent)
            connection.receive(minimumIncompleteLength: 20, maximumLength: 1000) { data, _, _, _ in
                answer = data.flatMap { try? JSONDecoder().decode(SharingAnswer.self, from: $0.dropFirst(4)) }
            }
        }
        await wait("answered") { answer != nil }
        XCTAssertEqual(answer?.result, "ended")
        XCTAssertEqual(host.people.count, 1)
        connection.cancel()
    }

    // MARK: - finding

    func testFinding() async {
        let browser = SharingBrowser()
        browser.start(isOnThisMacOnly: true)
        defer { browser.stop() }
        let name = host.name
        await wait("found") { browser.found.contains { $0.name == name } }
        let guest = SharingGuest([browser.found.first { $0.name == name }!.endpoint], code: host.code, name: "Ann", isOnThisMacOnly: true)
        guests.append(guest)
        guest.start()
        await wait("asking") { self.host.people.count == 1 }
        host.end()
        await wait("not found anymore") { !browser.found.contains { $0.name == name } }
    }

    // MARK: - documents

    /// An owner and three guests with a document, over real connections
    func testDocumentsOverConnections() async throws {
        let shapes = (0..<3000).map { "<rect macsvgid=\"r\($0)\" x=\"\($0)\" y=\"5\" width=\"10\" height=\"10\" style=\"fill:red;stroke:black\"/>" }.joined()
        let document = try XMLDocument(xmlString: "<svg macsvgid=\"root\">\(shapes)</svg>")
        let owner = SharedDocumentOwner(document)
        owner.send = { [host] message, name in MainActor.assumeIsolated { host!.send(message, to: name) } }
        host.didJoin = { owner.add($0.id, mayEdit: $0.mayEdit) }
        host.didReceive = { owner.receive($0, from: $1) }
        var followers: [SharedDocumentFollower] = []
        for number in 0..<3 {
            let guest = guest("Guest \(number)")
            let follower = SharedDocumentFollower()
            follower.send = { [weak guest] message in MainActor.assumeIsolated { guest?.send(message) } }
            guest.didReceive = { follower.receive($0) }
            followers.append(follower)
            await wait("asking") { self.host.people.count == number + 1 }
            host.accept(host.people[number].id, mayEdit: number < 2)
        }
        func run(_ turns: Int, edits: Bool) async throws {
            for turn in 0..<turns {
                if edits {
                    for (index, follower) in followers.enumerated() {
                        guard let copy = follower.document else { continue }
                        let command = EditCommand.setAttribute(element: "r\(turn % 7)", name: "x", value: "\(index * 100_000 + turn)", position: nil)
                        var placed: [PlacedCommand] = []
                        let inverse = try EditCommand.apply([command], to: copy) { placed.append(PlacedCommand(sharing: $0, in: copy, index: $1)) }
                        follower.didEdit(placed, inverse: inverse.map(\.command))
                    }
                }
                if turn.isMultiple(of: 20) { owner.check(); followers.forEach { $0.check() } } else { owner.flush(); followers.forEach { $0.flush() } }
                try await Task.sleep(for: .milliseconds(10))
            }
        }
        try await run(100, edits: false)
        XCTAssertTrue(followers.allSatisfy { $0.document != nil }, "Everyone has a copy")
        try await run(200, edits: true)
        try await run(150, edits: false)
        for follower in followers {
            XCTAssertEqual(follower.document?.editFingerprint, document.editFingerprint)
            XCTAssertFalse(follower.hasUnconfirmedEdits)
        }
        XCTAssertFalse(document.xmlString.contains("x=\"200199\""), "The third one may only watch")
        XCTAssertTrue(document.xmlString.contains("x=\"100199\"") || document.xmlString.contains("x=\"199\""), "One of the two last edits")
    }

    /// The largest number of viewers: one on a slow line, one who is lost for a while, and one who comes during the edits
    func testFiveViewersAtOnce() async throws {
        let shapes = (0..<3000).map { "<rect macsvgid=\"r\($0)\" x=\"\($0)\" y=\"5\" width=\"10\" height=\"10\" style=\"fill:red;stroke:black\"/>" }.joined()
        let document = try XMLDocument(xmlString: "<svg macsvgid=\"root\">\(shapes)</svg>")
        let size = try JSONEncoder().encode(DocumentCopy(document)).count
        let slowWire = try Wire(to: port!, toGuestPerSecond: size / 3), slowPort = await slowWire.start()
        let lostWire = try Wire(to: port!), lostPort = await lostWire.start()
        defer { slowWire.stop(); lostWire.stop() }

        let owner = SharedDocumentOwner(document)
        var left: [String] = [], joins = 0
        owner.send = { [host] message, name in MainActor.assumeIsolated { host!.send(message, to: name) } }
        host.didJoin = { joins += 1; owner.add($0.id, mayEdit: $0.mayEdit) }
        host.didLeave = { left.append($0.name); owner.remove($0.id) }
        host.didReceive = { owner.receive($0, from: $1) }

        var viewers: [SharingGuest] = [], followers: [SharedDocumentFollower] = []
        func add(_ port: UInt16?) {
            let guest = guest("Viewer \(viewers.count + 1)", port: port), follower = SharedDocumentFollower()
            follower.send = { [weak guest] message in MainActor.assumeIsolated { guest?.send(message) } }
            follower.isReceiving = { [weak guest] in MainActor.assumeIsolated { guest?.isReceivingLargeMessage ?? false } }
            guest.didReceive = { follower.receive($0) }
            viewers.append(guest)
            followers.append(follower)
        }
        // Four ask at the same time, and the owner answers them one after the other
        for port in [nil, nil, slowPort, lostPort] { add(port) }
        await wait("asking") { self.host.people.filter { $0.state == .asking }.count == 4 }
        for person in host.people { host.accept(person.id, mayEdit: false) }
        await wait("joined") { viewers.allSatisfy { $0.status == .joined } }

        var turn = 0
        func run(_ turns: Int, edits: Bool) async throws {
            for _ in 0..<turns {
                turn += 1
                if edits {
                    let command = EditCommand.setAttribute(element: "r\(turn % 50)", name: "x", value: "\(turn)", position: nil)
                    var placed: [PlacedCommand] = []
                    _ = try EditCommand.apply([command], to: document) { placed.append(PlacedCommand(sharing: $0, in: document, index: $1)) }
                    owner.didEdit(placed)
                }
                if turn.isMultiple(of: 20) { owner.check(); followers.forEach { $0.check() } } else { owner.flush(); followers.forEach { $0.flush() } }
                try await Task.sleep(for: .milliseconds(20))
            }
        }
        try await run(50, edits: true)
        XCTAssertNotNil(followers[0].document, "Nobody has to wait for the slow one")
        XCTAssertNotNil(followers[1].document, "Nobody has to wait for the slow one")
        XCTAssertNil(followers[2].document, "Slow enough to be a test")

        lostWire.cut(true)
        await wait("lost") { viewers[3].status == .returning }
        add(nil)
        await wait("asking") { self.host.people.last?.state == .asking && self.host.people.count == 5 }
        host.accept(host.people.last!.id, mayEdit: false)
        try await run(100, edits: true)
        XCTAssertNotEqual(followers[3].document?.editFingerprint, document.editFingerprint, "Lost, so it cannot have the edits")
        lostWire.cut(false)
        await wait("back") { viewers.allSatisfy { $0.status == .joined } }
        try await run(100, edits: true)

        let end = Date(timeIntervalSinceNow: 20)
        while Date() < end, !followers.allSatisfy({ $0.document?.editFingerprint == document.editFingerprint }) { try await run(20, edits: false) }
        for (index, follower) in followers.enumerated() {
            XCTAssertEqual(follower.document?.editFingerprint, document.editFingerprint, "Viewer \(index + 1)")
        }
        XCTAssertEqual(joins, 5, "The owner is asked once about each person")
        XCTAssertEqual(left, [])
        XCTAssertEqual(host.people.filter { $0.state == .joined && !$0.mayEdit }.count, 5)
    }
}
