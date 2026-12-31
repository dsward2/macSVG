//
//  ServerIdentityTests.swift
//  macSVGTests
//

import XCTest
import AppKit

/// Which servers get the password
final class ServerIdentityTests: XCTestCase {

    private let suite = "ServerIdentityTests"
    private var defaults: UserDefaults!
    private var alerts: [NSAlert] = []

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    private func identity(_ answer: NSApplication.ModalResponse) -> ServerIdentity {
        ServerIdentity(defaults: defaults) { self.alerts.append($0); return answer }
    }

    private func key(_ text: String) -> Data { Data([0, 0, 0, 7]) + Data("ssh-rsa".utf8) + Data(text.utf8) }

    func testNewServerIsAskedOnce() {
        XCTAssertTrue(identity(.alertFirstButtonReturn).isTrusted(host: "Example.com ", port: "", key: key("a")))
        XCTAssertEqual(alerts.count, 1)
        XCTAssertTrue(alerts[0].informativeText.contains("ssh-rsa\n" + ServerIdentity.fingerprint(of: key("a"))))
        XCTAssertTrue(identity(.alertSecondButtonReturn).isTrusted(host: "example.com", port: "22", key: key("a")))
        XCTAssertEqual(alerts.count, 1)
        XCTAssertEqual(identity(.cancel).check(host: "example.com", port: "2222", key: key("a")), .new)
    }

    func testRefusedServerIsNotRemembered() {
        XCTAssertFalse(identity(.alertSecondButtonReturn).isTrusted(host: "h", port: "22", key: key("a")))
        XCTAssertEqual(identity(.cancel).check(host: "h", port: "22", key: key("a")), .new)
    }

    func testChangedKey() {
        _ = identity(.alertFirstButtonReturn).isTrusted(host: "h", port: "22", key: key("a"))
        // The Return key cancels
        XCTAssertFalse(identity(.alertFirstButtonReturn).isTrusted(host: "h", port: "22", key: key("b")))
        XCTAssertEqual(alerts.last?.buttons.first?.title, "Cancel")
        XCTAssertEqual(alerts.last?.alertStyle, .critical)
        XCTAssertEqual(identity(.cancel).check(host: "h", port: "22", key: key("a")), .known)
        XCTAssertTrue(identity(.alertSecondButtonReturn).isTrusted(host: "h", port: "22", key: key("b")))
        XCTAssertEqual(identity(.cancel).check(host: "h", port: "22", key: key("b")), .known)
        XCTAssertEqual(identity(.cancel).check(host: "h", port: "22", key: key("a")),
                       .changed(before: ServerIdentity.fingerprint(of: key("b"))))
    }

    func testNoKeyIsNeverTrusted() {
        XCTAssertFalse(identity(.alertFirstButtonReturn).isTrusted(host: "h", port: "22", key: Data()))
        XCTAssertTrue(alerts.isEmpty)
    }

    /// As ssh-keygen -l shows it
    func testFingerprint() {
        XCTAssertEqual(ServerIdentity.fingerprint(of: Data("abc".utf8)), "SHA256:ungWv48Bz+pBQUDeXa4iI7ADYaOWF3qctBD/YfIAFa0")
        XCTAssertEqual(ServerIdentity.type(of: key("x")), "ssh-rsa")
        XCTAssertEqual(ServerIdentity.type(of: Data([0, 0, 9, 9, 1])), "unknown")
    }

    func testTransferPaths() {
        XCTAssertEqual(ServerPath.transferPath(for: "~/my files/é.svg"), "my files/é.svg")
        XCTAssertEqual(ServerPath.transferPath(for: "/a/~/b.svg"), "/a/~/b.svg")
        XCTAssertEqual(ServerPath.transferPath(for: "b.svg"), "b.svg")
        XCTAssertEqual(["", "~", "~/", "~/a", "/a/", "a"].map { ServerPath.transferPath(forFolder: $0) }, [".", ".", ".", "a", "/a/", "a"])
    }
}
