//
//  ServerIdentity.swift
//  macSVG
//

import AppKit
import CryptoKit

/// Checks that an SSH or SFTP server is the one it was before. Each server has a key that no other computer has.
/// macSVG asks about a server that it does not know yet, and warns if the key of a known server has changed, because
/// another computer could pose as the server to get the password.
@objc(MacSVGServerIdentity)
final class ServerIdentity: NSObject {

    enum Check: Equatable {
        case known, new
        case changed(before: String)     // its fingerprint
    }

    private static let defaultsKey = "KnownSSHServers"

    private let defaults: UserDefaults
    private let ask: (NSAlert) -> NSApplication.ModalResponse

    init(defaults: UserDefaults = .standard, ask: @escaping (NSAlert) -> NSApplication.ModalResponse = { $0.runModal() }) {
        self.defaults = defaults
        self.ask = ask
    }

    /// Host names are the same in capital letters, and a server on another port can be another computer.
    static func name(host: String, port: String) -> String {
        "[\(host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())]:\(Int(port.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 22)"
    }

    /// As `ssh` and `ssh-keygen -l` show it
    static func fingerprint(of key: Data) -> String {
        "SHA256:" + Data(SHA256.hash(data: key)).base64EncodedString().replacingOccurrences(of: "=", with: "")
    }

    /// The type at the start of a key, such as `ssh-rsa`
    static func type(of key: Data) -> String {
        let bytes = [UInt8](key.prefix(64))
        guard bytes.count > 4 else { return "unknown" }
        let length = bytes[0..<4].reduce(0) { $0 << 8 | Int($1) }
        guard length > 0, length <= bytes.count - 4 else { return "unknown" }
        return String(decoding: bytes[4..<4 + length], as: UTF8.self)
    }

    func check(host: String, port: String, key: Data) -> Check {
        guard let before = defaults.dictionary(forKey: Self.defaultsKey)?[Self.name(host: host, port: port)] as? Data else { return .new }
        return before == key ? .known : .changed(before: Self.fingerprint(of: before))
    }

    private func remember(host: String, port: String, key: Data) {
        var servers = defaults.dictionary(forKey: Self.defaultsKey) ?? [:]
        servers[Self.name(host: host, port: port)] = key
        defaults.set(servers, forKey: Self.defaultsKey)
    }

    /// Whether the password can be sent to this server. Asks the user, if it is not known.
    func isTrusted(host: String, port: String, key: Data) -> Bool {
        guard key.isEmpty == false else { return false }
        let host = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let alert = NSAlert()
        let trustButton: NSApplication.ModalResponse
        let fingerprint = "\(Self.type(of: key))\n\(Self.fingerprint(of: key))"

        switch check(host: host, port: port, key: key) {
        case .known:
            return true
        case .new:
            alert.messageText = "Do you trust the server “\(host)”?"
            alert.informativeText = """
                macSVG does not know this server yet. To be sure that no other computer poses as it, compare its \
                key fingerprint with the one from the person who runs the server:

                \(fingerprint)

                Your password has not been sent. If you connect, macSVG remembers this server and warns you if its key changes.
                """
            alert.addButton(withTitle: "Connect")
            alert.addButton(withTitle: "Cancel")
            trustButton = .alertFirstButtonReturn
        case .changed(let before):
            alert.alertStyle = .critical
            alert.messageText = "The key of the server “\(host)” has changed"
            alert.informativeText = """
                Another computer may be posing as this server to get your password. It is also possible that the \
                server was set up again. Connect only if you know that this is the reason.

                Now: \(fingerprint)

                Before: \(before)

                Your password has not been sent.
                """
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Trust New Key")
            alert.buttons[1].hasDestructiveAction = true
            trustButton = .alertSecondButtonReturn
        }
        guard ask(alert) == trustButton else { return false }
        remember(host: host, port: port, key: key)
        return true
    }

    @objc(isTrustedHost:port:key:)
    static func isTrusted(host: String, port: String, key: Data) -> Bool {
        let check = { ServerIdentity().isTrusted(host: host, port: port, key: key) }
        return Thread.isMainThread ? check() : DispatchQueue.main.sync(execute: check)
    }
}
