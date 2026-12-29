//
//  SharingInternetTests.swift
//  macSVGTests
//

import dnssd
import Network
import XCTest

/// Never asks a real router.
@MainActor
final class SharingInternetTests: XCTestCase {
    private var hosts: [SharingHost] = []
    private var guests: [SharingGuest] = []

    override func tearDown() async throws {
        guests.forEach { $0.leave() }
        hosts.forEach { $0.end() }
        (guests, hosts) = ([], [])
    }

    private func wait(_ what: String, seconds: Double = 10, line: UInt = #line, until isDone: () -> Bool) async {
        let end = Date(timeIntervalSinceNow: seconds)
        while !isDone() {
            if Date() > end { return XCTFail("Not \(what)", line: line) }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    private func host(port: UInt16? = nil) -> SharingHost {
        let host = SharingHost(name: "Test", isOnThisMacOnly: true)
        host.isAnnounced = false
        host.fixedPort = port
        host.makeRouterPort = { TestRouter() }
        hosts.append(host)
        return host
    }

    private func guest(_ host: SharingHost, code: InvitationCode? = nil) -> SharingGuest {
        guard case let .ready(port) = host.status else { fatalError("not ready") }
        let guest = SharingGuest([SharingNetwork.endpoint(address: "127.0.0.1:\(port)")!], code: code ?? host.code, name: "Ann", isOnThisMacOnly: true)
        guests.append(guest)
        guest.start()
        return guest
    }

    private func isReady(_ host: SharingHost) -> Bool { if case .ready = host.status { true } else { false } }
    private func hasEnded(_ guest: SharingGuest) -> Bool { if case .ended = guest.status { true } else { false } }

    private final class TestRouter: RouterPort {
        static var all: [TestRouter] = []
        var port: UInt16?, isOpen = false
        override func start(port: UInt16?) { self.port = port; isOpen = true; Self.all.append(self); didChange(.asking) }
        override func stop() { isOpen = false }
    }

    // MARK: - attempts

    private let far = NWEndpoint.Host.ipv4(IPv4Address("203.0.113.5")!), near = NWEndpoint.Host.ipv4(IPv4Address("192.168.1.7")!)

    func testWrongCodesBlockOneAddress() {
        var attempts = SharingAttempts()
        let start = Date(timeIntervalSinceReferenceDate: 0)
        for number in 0..<10 {
            XCTAssertTrue(attempts.begin(from: far, at: start), "\(number)")
            attempts.didFail(.wrongCode, from: far, at: start)
            attempts.didEnd(from: far)
        }
        XCTAssertFalse(attempts.begin(from: far, at: start + 599))
        XCTAssertTrue(attempts.begin(from: near, at: start))
        XCTAssertTrue(attempts.begin(from: far, at: start + 601))
        attempts.didFail(.wrongCode, from: far, at: start + 601)
        XCTAssertTrue(attempts.begin(from: far, at: start + 602))
    }

    func testDecliningThreeTimesBlocks() {
        var attempts = SharingAttempts()
        for isAllowed in [true, true, true, false] {
            XCTAssertEqual(attempts.begin(from: far), isAllowed)
            attempts.didEnd(from: far)
            attempts.didFail(.declined, from: far)
        }
    }

    func testNumberOfAttemptsAtOnce() {
        var attempts = SharingAttempts()
        XCTAssertEqual((0..<9).filter { _ in attempts.begin(from: far) }.count, SharingAttempts.largestNumberFromOneAddress)
        let others = (1...30).map { NWEndpoint.Host.ipv4(IPv4Address("203.0.114.\($0)")!) }
        XCTAssertEqual(others.filter { attempts.begin(from: $0) }.count, SharingAttempts.largestNumberFromInternet - 5)
        // People nearby still can
        let nearby = (1...30).map { NWEndpoint.Host.ipv4(IPv4Address("192.168.1.\($0)")!) }
        XCTAssertEqual(nearby.filter { attempts.begin(from: $0) }.count, SharingAttempts.largestNumber - SharingAttempts.largestNumberFromInternet)
        for _ in 0..<5 { attempts.didEnd(from: far) }
        attempts.didEnd(from: far)      // once too often
        XCTAssertTrue(attempts.begin(from: far))
    }

    func testAddresses() {
        func address(_ text: String) -> String { SharingAttempts.address(NWEndpoint.Host(text)) }
        XCTAssertEqual(address("203.0.113.5"), "203.0.113.5")
        XCTAssertEqual(address("::ffff:203.0.113.5"), "203.0.113.5")
        XCTAssertEqual(address("2001:db8:1:2::1"), address("2001:db8:1:2:ffff::9"))
        XCTAssertNotEqual(address("2001:db8:1:2::1"), address("2001:db8:1:3::1"))
        for text in ["10.1.2.3", "172.16.0.1", "172.31.0.1", "192.168.0.1", "100.64.0.1", "127.0.0.1", "169.254.1.1", "0.0.0.0", "::1", "fe80::1", "fd00::1", "::ffff:10.0.0.1"] {
            XCTAssertFalse(SharingAddress.isPublic(NWEndpoint.Host(text)), text)
        }
        for text in ["8.8.8.8", "172.32.0.1", "100.128.0.1", "2600::1", "::ffff:8.8.8.8"] {
            XCTAssertTrue(SharingAddress.isPublic(NWEndpoint.Host(text)), text)
        }
    }

    /// With real connections: after ten wrong codes, not even the right one works, but whoever has joined stays.
    func testBlockedConnections() async {
        let host = host()
        host.start()
        await wait("listening") { self.isReady(host) }
        let ann = guest(host)
        await wait("asking") { host.people.count == 1 }
        host.accept(host.people[0].id, mayEdit: true)
        await wait("joined") { ann.status == .joined }
        for _ in 1...SharingAttempts.limit {
            let wrong = guest(host, code: InvitationCode())
            await wait("refused") { self.hasEnded(wrong) }
        }
        let right = guest(host)
        await wait("blocked") { self.hasEnded(right) }
        XCTAssertEqual(host.people.count, 1)
        XCTAssertEqual(ann.status, .joined)
    }

    // MARK: - ports

    func testFixedPort() async {
        let first = host(port: 28475)
        first.start()
        await wait("listening") { self.isReady(first) }
        XCTAssertEqual(first.status, .ready(port: 28475))
        first.makeNewCode()
        await wait("listening again") { self.isReady(first) }
        XCTAssertEqual(first.status, .ready(port: 28475))
        let second = host(port: 28475)
        second.start()
        guard case let .failed(reason) = second.status else { return XCTFail("\(second.status)") }
        XCTAssertTrue(reason.contains("28475 already"), reason)
        second.end()
        let third = host(port: 28475)     // the second one must not have released it
        third.start()
        XCTAssertFalse(isReady(third))
        first.end()
        let fourth = host(port: 28475)
        fourth.start()
        await wait("listening") { self.isReady(fourth) }
    }

    func testFixedPortOfAnotherApp() async throws {
        let socket = Darwin.socket(AF_INET6, SOCK_STREAM, 0)
        defer { close(socket) }
        var address = sockaddr_in6()
        address.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        address.sin6_family = sa_family_t(AF_INET6)
        address.sin6_port = UInt16(28476).bigEndian
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(socket, $0, socklen_t(MemoryLayout<sockaddr_in6>.size)) }
        }
        XCTAssertEqual(result, 0)
        XCTAssertEqual(Darwin.listen(socket, 1), 0)
        let host = host(port: 28476)
        host.start()
        await wait("failed") { if case .failed = host.status { true } else { false } }
    }

    // MARK: - router

    func testRouterPort() async throws {
        TestRouter.all = []
        let host = host()
        host.setInternetWay(.router)
        XCTAssertEqual(host.internetStatus, .off)
        XCTAssertTrue(TestRouter.all.isEmpty)       // no port yet
        host.start()
        await wait("asking") { host.internetStatus == .asking }
        let router = try XCTUnwrap(TestRouter.all.last)
        XCTAssertEqual(host.status, .ready(port: try XCTUnwrap(router.port)))
        router.didChange(.open(address: "203.0.113.5", port: 4000))
        XCTAssertEqual(host.internetStatus, .open("203.0.113.5:4000"))
        host.makeNewCode()
        await wait("listening again") { self.isReady(host) }
        XCTAssertEqual(TestRouter.all.count, 1)     // the same port stays open
        XCTAssertTrue(router.isOpen)
        host.setInternetWay(.none)
        XCTAssertFalse(router.isOpen)
        XCTAssertEqual(host.internetStatus, .off)
        router.didChange(.open(address: "203.0.113.5", port: 4000))      // too late
        XCTAssertEqual(host.internetStatus, .off)
        host.setInternetWay(.router)
        XCTAssertEqual(TestRouter.all.count, 2)
        host.end()
        XCTAssertFalse(TestRouter.all[1].isOpen)
        XCTAssertEqual(host.internetStatus, .off)
    }

    func testManualAddress() async throws {
        TestRouter.all = []
        let host = host()
        host.setInternetWay(.manual(address: "me.example.org"))
        host.start()
        await wait("listening") { self.isReady(host) }
        guard case let .ready(port) = host.status else { return }
        XCTAssertEqual(host.internetStatus, .open("me.example.org:\(port)"))
        host.setInternetWay(.manual(address: " 203.0.113.5:99 "))
        XCTAssertEqual(host.internetStatus, .open("203.0.113.5:99"))
        XCTAssertTrue(TestRouter.all.isEmpty)
        // Only the address is asked for, and nothing is opened
        host.setInternetWay(.manual(address: ""))
        XCTAssertEqual(TestRouter.all.count, 1)
        XCTAssertNil(TestRouter.all[0].port)
        TestRouter.all[0].didChange(.open(address: "203.0.113.5", port: nil))
        XCTAssertEqual(host.internetStatus, .open("203.0.113.5:\(port)"))
        XCTAssertEqual(SharingHost.outsideAddress("2001:db8::1", port: 5), "[2001:db8::1]:5")
        XCTAssertEqual(SharingHost.outsideAddress("[2001:db8::1]:6", port: 5), "[2001:db8::1]:6")
        for wrong in ["", "a b", "host:", "host:0", "host:70000", "http://a.org/"] { XCTAssertNil(SharingHost.outsideAddress(wrong, port: 5), wrong) }
    }

    func testAnswersOfRouters() {
        func state(_ error: Int, _ address: UInt32, _ port: UInt16, only: Bool = false) -> RouterPort.State {
            RouterPort.state(DNSServiceErrorType(error), address: address, port: port, isAddressOnly: only)
        }
        XCTAssertEqual(state(0, 0xCB007105, 4000), .open(address: "203.0.113.5", port: 4000))
        XCTAssertEqual(state(0, 0xCB007105, 0, only: true), .open(address: "203.0.113.5", port: nil))
        XCTAssertEqual(state(0, 0xCB007105, 0), .failed(RouterPort.noAnswer))
        XCTAssertEqual(state(0, 0, 0), .failed(RouterPort.noAnswer))
        XCTAssertEqual(state(0, 0x64400001, 4000), .failed(RouterPort.sharedAddress))
        XCTAssertEqual(state(kDNSServiceErr_DoubleNAT, 0x0A000001, 4000), .failed(RouterPort.sharedAddress))
        XCTAssertEqual(state(kDNSServiceErr_NATPortMappingDisabled, 0, 0), .failed(RouterPort.noAnswer))
    }
}
