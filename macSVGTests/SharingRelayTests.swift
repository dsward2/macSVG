//
//  SharingRelayTests.swift
//  macSVGTests
//

import Network
import XCTest

/// With the real relay program, on this Mac only
@MainActor
final class SharingRelayTests: XCTestCase {
    private static let key = "ABCD-EFGH-JKLM-NPQR-STUV"
    private var hosts: [SharingHost] = []
    private var guests: [SharingGuest] = []
    private var relays: [Process] = []
    private var folder: URL!
    private var port: UInt16 = 0

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        port = UInt16.random(in: 21000...48000)
    }

    override func tearDown() async throws {
        guests.forEach { $0.leave() }
        hosts.forEach { $0.end() }
        relays.forEach { $0.terminate() }
        (guests, hosts, relays) = ([], [], [])
        try FileManager.default.removeItem(at: folder)
    }

    private func wait(_ what: String, seconds: Double = 15, line: UInt = #line, until isDone: () -> Bool) async {
        let end = Date(timeIntervalSinceNow: seconds)
        while !isDone() {
            if Date() > end { return XCTFail("Not \(what)", line: line) }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    @discardableResult
    private func startRelay(documents: Int = 3) throws -> Process {
        let keyFile = folder.appending(path: "key.txt")
        try Self.key.write(to: keyFile, atomically: true, encoding: .utf8)
        let program = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "relay/macsvg-relay.py")
        let relay = Process()
        relay.executableURL = URL(filePath: "/usr/bin/python3")
        relay.arguments = [program.path, "--host", "127.0.0.1", "--port", "\(port)", "--documents", "\(documents)", "--key-file", keyFile.path]
        relay.standardOutput = FileHandle.nullDevice
        try relay.run()
        relays.append(relay)
        return relay
    }

    private func host(key: String = SharingRelayTests.key, address: String? = nil) -> SharingHost {
        let host = SharingHost(name: "Test", isOnThisMacOnly: true)
        host.isAnnounced = false
        host.setInternetWay(.relay(address: address ?? "127.0.0.1:\(port)", key: key))
        host.start()
        hosts.append(host)
        return host
    }

    private func address(_ host: SharingHost) -> String? { if case let .open(address) = host.internetStatus { address } else { nil } }
    private func failure(_ host: SharingHost) -> String? { if case let .failed(reason) = host.internetStatus { reason } else { nil } }
    private func reason(_ guest: SharingGuest) -> String? { if case let .ended(reason) = guest.status { reason } else { nil } }

    private func guest(_ host: SharingHost, _ name: String = "Ann", code: InvitationCode? = nil) -> SharingGuest {
        let guest = SharingGuest([SharingNetwork.endpoint(address: address(host)!, allowsNames: false)!], code: code ?? host.code, name: name, isOnThisMacOnly: true)
        guest.timeBetweenAttempts = 0.1
        guests.append(guest)
        guest.start()
        return guest
    }

    private func joined(_ host: SharingHost, _ name: String = "Ann") async -> SharingGuest {
        let guest = guest(host, name)
        await wait("asking") { host.people.contains { $0.name == name && $0.state == .asking } }
        if let person = host.people.last { host.accept(person.id, mayEdit: true) }
        await wait("joined") { guest.status == .joined }
        return guest
    }

    func testJoiningThroughARelay() async throws {
        try startRelay()
        let host = host()
        await wait("open") { self.address(host) != nil }
        guard case let .ready(ownPort) = host.status else { return XCTFail("not ready") }
        XCTAssertNotEqual(address(host), "127.0.0.1:\(ownPort)", "Not directly")
        var received: [SharingMessage] = []
        host.didReceive = { message, _ in received.append(message) }
        let ann = await joined(host), ben = await joined(host, "Ben")
        var texts = 0
        for guest in [ann, ben] {
            guest.didReceive = { if case .have = $0 { texts += 1 } }
            for step in 0..<200 { guest.send(.have(step: step, needsCopy: false)) }
        }
        for step in 0..<200 { for person in host.people { host.send(.have(step: step, needsCopy: false), to: person.id) } }
        await wait("all") { received.count == 400 && texts == 400 }

        // Longer than the silence that ends a connection
        try await Task.sleep(for: .seconds(8))
        XCTAssertEqual([ann.status, ben.status], [.joined, .joined])

        // The last word arrives
        host.end()
        await wait("told") { self.reason(ann)?.contains("stopped sharing") ?? false && self.reason(ben)?.contains("stopped sharing") ?? false }
    }

    func testLargeDocument() async throws {
        try startRelay()
        let host = host()
        await wait("open") { self.address(host) != nil }
        let shapes = (0..<60_000).map { "<rect macsvgid=\"r\($0)\" x=\"\($0)\" y=\"5\" width=\"10\" height=\"10\"/>" }.joined()
        let copy = try DocumentCopy(try XMLDocument(xmlString: "<svg macsvgid=\"root\">\(shapes)</svg>"))
        let guest = await joined(host)
        var got: DocumentCopy?
        guest.didReceive = { if case let .copy(copy, _, _) = $0 { got = copy } }
        host.send(.copy(copy, step: 0, lastEdit: 0), to: host.people[0].id)
        await wait("here", seconds: 30) { got != nil }
        XCTAssertEqual(try got?.makeDocument().editFingerprint, try copy.makeDocument().editFingerprint)
        XCTAssertEqual(guest.status, .joined)
    }

    /// The relay gives the same port again, so the invitation stays right, and those who have joined come back.
    func testRelayStartsAgain() async throws {
        let relay = try startRelay()
        let host = host()
        await wait("open") { self.address(host) != nil }
        let before = address(host), guest = await joined(host)
        relay.terminate()
        await wait("lost") { guest.status == .returning && self.failure(host)?.contains("keeps trying") ?? false }
        try startRelay()
        await wait("open again") { self.address(host) != nil }
        XCTAssertEqual(address(host), before)
        await wait("back") { guest.status == .joined && host.people.first?.state == .joined }
        XCTAssertEqual(host.people.count, 1)
    }

    func testANewCodeWorksThroughTheRelay() async throws {
        try startRelay()
        let host = host()
        await wait("open") { self.address(host) != nil }
        let old = host.code, before = address(host), ann = await joined(host)
        host.makeNewCode()
        await wait("listening") { if case .ready = host.status { true } else { false } }
        XCTAssertEqual(address(host), before)
        let ben = guest(host, "Ben", code: old)
        await wait("refused") { self.reason(ben)?.contains("not right") ?? false }
        _ = await joined(host, "Eva")
        XCTAssertEqual(ann.status, .joined)
    }

    /// Those who come through the relay are counted apart from those on this Mac.
    func testWrongCodesAreBlocked() async throws {
        try startRelay()
        let host = host()
        await wait("open") { self.address(host) != nil }
        for _ in 0..<SharingAttempts.limit {
            let guest = guest(host, code: InvitationCode())
            await wait("refused") { self.reason(guest) != nil }
        }
        let guest = guest(host)
        await wait("blocked") { self.reason(guest) != nil }
        XCTAssertEqual(host.people, [])
    }

    func testProblems() async throws {
        let nobody = host()
        await wait("not reached") { self.failure(nobody)?.contains("cannot be reached") ?? false }
        try startRelay(documents: 1)
        await wait("found later") { self.address(nobody) != nil }
        let full = host(), wrong = host(key: "ABCD-EFGH-JKLM-NPQR-XXXX"), noAddress = host(address: "a b")
        await wait("full") { self.failure(full)?.contains("in use") ?? false }
        await wait("wrong key") { self.failure(wrong)?.contains("access key") ?? false }
        await wait("no address") { self.failure(noAddress)?.contains("not an address") ?? false }

        // Something else, such as macSVG itself, or a web server
        let other = SharingHost(name: "Other", isOnThisMacOnly: true)
        other.isAnnounced = false
        hosts.append(other)
        other.start()
        await wait("ready") { if case .ready = other.status { true } else { false } }
        guard case let .ready(otherPort) = other.status else { return }
        let confused = host(address: "127.0.0.1:\(otherPort)")
        await wait("not a relay", seconds: 20) { self.failure(confused) != nil }

        // The port is free again after the end
        nobody.end()
        try await Task.sleep(for: .milliseconds(300))
        let next = host()
        await wait("free") { self.address(next) != nil }
    }

    func testTyping() {
        XCTAssertEqual(SharingRelay.endpoint("relay.example.com"), SharingNetwork.endpoint(address: "relay.example.com:8475"))
        XCTAssertEqual(SharingRelay.endpoint(" 203.0.113.5:9000 "), SharingNetwork.endpoint(address: "203.0.113.5:9000"))
        XCTAssertNil(SharingRelay.endpoint(""))
        XCTAssertNil(SharingRelay.endpoint("a b"))
        XCTAssertEqual(SharingRelay.clean(" abcd-EF 12\n"), "ABCDEF12")
        XCTAssertTrue(SharingRelay.isKey(Self.key))
        XCTAssertFalse(SharingRelay.isKey("ABCD-EFGH"))
    }
}
