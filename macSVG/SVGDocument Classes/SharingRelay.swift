//
//  SharingRelay.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import CryptoKit
import Foundation
import Network

/// Lets people join through a relay, `relay/macsvg-relay.py`, if the router cannot open a port.
///
/// This Mac connects to the relay, which opens a port for the document. When someone connects to that port, this Mac makes
/// another connection to the relay, and from then on both Macs talk as if they were connected directly. All of that is
/// encrypted between the two Macs, so the relay cannot read it. The access key is not for that. It only decides who may
/// use the relay, and is never sent.
@MainActor
final class SharingRelay {
    enum State: Hashable {
        case asking
        /// The address for others, such as `203.0.113.5:8476`
        case open(String)
        /// `isFinal` if it does not try again
        case failed(String, isFinal: Bool)
    }

    static let usualPort: UInt16 = 8475
    static let shortestKey = 16

    var didChange: (State) -> Void = { _ in }
    /// Someone wants to join. Returns the settings to accept the connection with, or nil for nobody.
    var parameters: () -> NWParameters? = { nil }
    /// The connection of that person, not started yet, and their address
    var didAccept: (NWConnection, NWEndpoint.Host?) -> Void = { _, _ in }

    var timeBetweenAttempts = 2.0
    var timeBetweenSignals = 10.0
    private static let longestSilence = 25.0

    private let address: String
    private let endpoint: NWEndpoint?
    private let key: SymmetricKey
    private let isOnThisMacOnly: Bool
    /// The relay gives the same port to this Mac again after a lost connection.
    private let secret = SymmetricKey(size: .bits256).withUnsafeBytes { $0.map { String(format: "%02x", $0) }.joined() }
    private var port: UInt16?
    private var line: RelayLine?
    private var signals: Timer?
    private var lastReceived = Date()
    private var isOver = true
    private var passages: [ObjectIdentifier: RelayPassage] = [:]

    init(address: String, key: String, isOnThisMacOnly: Bool = false) {
        self.address = address.trimmingCharacters(in: .whitespaces)
        endpoint = Self.endpoint(address)
        self.key = SymmetricKey(data: Data(Self.clean(key).utf8))
        self.isOnThisMacOnly = isOnThisMacOnly
    }

    /// The port can be missing. Nil if it is not an address.
    static func endpoint(_ typed: String) -> NWEndpoint? {
        SharingHost.outsideAddress(typed, port: usualPort).flatMap { SharingNetwork.endpoint(address: $0) }
    }

    /// Small letters, spaces and dashes do not matter.
    static func clean(_ key: String) -> String {
        String(String.UnicodeScalarView(key.uppercased().unicodeScalars.filter { ("A"..."Z").contains($0) || ("0"..."9").contains($0) }))
    }

    static func isKey(_ typed: String) -> Bool { clean(typed).count >= shortestKey }

    // MARK: the connection that stays

    func start() {
        isOver = false
        didChange(.asking)
        connect()
    }

    /// The port is free again. Those who have joined through it stay until their connection ends.
    func stop() {
        guard !isOver else { return }
        isOver = true
        signals?.invalidate()
        signals = nil
        line?.send(Request(do: "end"))
        line?.finish()
        line = nil
        passages.values.filter { !$0.isConnected }.forEach { $0.close() }
    }

    private struct Request: Encodable {
        var `do`: String
        var port: UInt16?
        var secret: String?
        var guest: String?
    }

    private struct Answer: Decodable {
        var port: UInt16?
        var error: String?
        var guest: String?
        var address: String?
        var taken: Int?
    }

    private func openLine() -> RelayLine? {
        endpoint.map { RelayLine($0, key: key, isOnThisMacOnly: isOnThisMacOnly) }
    }

    private func connect() {
        guard !isOver else { return }
        guard let line = openLine() else { return fail("“\(address)” is not an address.", isFinal: true) }
        self.line = line
        lastReceived = Date()
        line.didEnd = { [weak self, weak line] problem in
            guard let self, let line, line === self.line else { return }
            switch problem {
            case .notRelay: self.fail("There is no macSVG relay at \(self.address), or it has another version.", isFinal: true)
            case .notReached: self.tryAgain("The relay at \(self.address) cannot be reached. macSVG keeps trying.")
            case .lost: self.tryAgain("The connection to the relay was lost. macSVG keeps trying.")
            }
        }
        line.didReceive = { [weak self, weak line] data in
            guard let self, let line, line === self.line, let answer = try? JSONDecoder().decode(Answer.self, from: data) else { return }
            self.receive(answer, line)
        }
        line.start(Request(do: "share", port: port, secret: secret))
        signals?.invalidate()
        signals = Timer.scheduledTimer(withTimeInterval: timeBetweenSignals, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.signal() }
        }
    }

    private func signal() {
        guard let line, line.isSignedIn else { return }
        if Date().timeIntervalSince(lastReceived) > max(Self.longestSilence, timeBetweenSignals * 2.5) {
            return tryAgain("The connection to the relay was lost. macSVG keeps trying.")
        }
        line.send(Request(do: "signal"))
    }

    private func receive(_ answer: Answer, _ line: RelayLine) {
        lastReceived = Date()
        if let error = answer.error {
            switch error {
            case "key": fail("The relay does not accept this access key.", isFinal: true)
            case "full": fail("All ports of the relay are in use. Try again later.", isFinal: true)
            default: fail("The relay has another version than this macSVG needs.", isFinal: true)
            }
        } else if let port = answer.port {
            self.port = port
            // Links can only have numbers, so this is the address that the name stands for
            let found = line.remoteHost.map { host in
                let text = "\(host)".prefix { $0 != "%" }
                return text.contains(":") ? "[\(text)]" : String(text)
            }
            didChange(found.map { .open("\($0):\(port)") } ?? .failed("The relay has no address.", isFinal: true))
        } else if let guest = answer.guest {
            take(guest, from: answer.address)
        }
    }

    private func fail(_ reason: String, isFinal: Bool) {
        line?.close()
        line = nil
        signals?.invalidate()
        signals = nil
        if isFinal { isOver = true }
        didChange(.failed(reason, isFinal: isFinal))
    }

    private func tryAgain(_ reason: String) {
        fail(reason, isFinal: false)
        DispatchQueue.main.asyncAfter(deadline: .now() + timeBetweenAttempts) { [weak self] in
            MainActor.assumeIsolated {
                if let self, self.line == nil { self.connect() }
            }
        }
    }

    // MARK: people

    private func take(_ guest: String, from address: String?) {
        // The one who shares has limits of their own, but a relay could ask for any number
        guard passages.count < 40, let parameters = parameters(), let line = openLine() else { return }
        let host = address.flatMap { text -> NWEndpoint.Host? in
            IPv4Address(text).map { .ipv4($0) } ?? IPv6Address(text).map { .ipv6($0) }
        }
        let passage = RelayPassage(line, parameters)
        let id = ObjectIdentifier(passage)
        passages[id] = passage
        passage.didAccept = { [weak self] in
            guard let self, !self.isOver else { return $0.cancel() }
            self.didAccept($0, host)
        }
        passage.didEnd = { [weak self] in self?.passages[id] = nil }
        line.didReceive = { [weak passage] data in
            guard (try? JSONDecoder().decode(Answer.self, from: data))?.taken != nil else { passage?.close(); return }
            passage?.wasTaken()
        }
        line.didEnd = { [weak passage] _ in passage?.close() }
        line.start(Request(do: "take", guest: guest))
    }
}

/// A connection to the relay. After signing in, both sides send lines of JSON.
@MainActor
private final class RelayLine {
    enum Problem { case notReached, notRelay, lost }

    var didReceive: (Data) -> Void = { _ in }
    /// Only once, and not after `close()`
    var didEnd: (Problem) -> Void = { _ in }
    private(set) var isSignedIn = false

    private let connection: NWConnection
    private let key: SymmetricKey
    private var received = Data()
    private var isReady = false
    private var isOver = false
    private var isPassage = false
    private static let largestLine = 4096

    init(_ endpoint: NWEndpoint, key: SymmetricKey, isOnThisMacOnly: Bool) {
        self.key = key
        connection = NWConnection(to: endpoint, using: SharingNetwork.plainParameters(isOnThisMacOnly: isOnThisMacOnly))
    }

    var remoteHost: NWEndpoint.Host? {
        guard case let .hostPort(host, _) = connection.currentPath?.remoteEndpoint else { return nil }
        return host
    }

    func start(_ request: some Encodable) {
        connection.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                guard let self else { return }
                switch state {
                case .ready:
                    self.isReady = true
                    self.receive(request)
                case .waiting, .failed: self.end(self.isReady ? .lost : .notReached)
                default: break
                }
            }
        }
        connection.start(queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
            MainActor.assumeIsolated {
                if let self, !self.isSignedIn { self.end(self.isReady ? .notRelay : .notReached) }
            }
        }
    }

    func send(_ request: some Encodable) {
        guard isSignedIn, let body = try? JSONEncoder().encode(request) else { return }
        connection.send(content: body + Data("\n".utf8), completion: .idempotent)
    }

    private func receive(_ request: some Encodable) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: Self.largestLine) { [weak self] data, _, isComplete, error in
            MainActor.assumeIsolated {
                guard let self, !self.isOver else { return }
                self.received.append(data ?? Data())
                while !self.isPassage, !self.isOver, let end = self.received.firstIndex(of: 10) {
                    let line = Data(self.received[..<end])
                    self.received = Data(self.received[(end + 1)...])
                    if self.isSignedIn { self.didReceive(line) } else { self.signIn(line, request) }
                }
                if self.isOver || self.isPassage { return }
                if isComplete || error != nil { return self.end(.lost) }
                if self.received.count >= Self.largestLine { return self.end(self.isSignedIn ? .lost : .notRelay) }
                self.receive(request)
            }
        }
    }

    /// Proves that this Mac knows the key. The relay sends another number each time, so the proof is of no use to others.
    private func signIn(_ greeting: Data, _ request: some Encodable) {
        let words = String(decoding: greeting, as: UTF8.self).split(whereSeparator: \.isWhitespace)
        guard words.count == 3, words[0] == "macSVG-relay", words[1] == "1", let body = try? JSONEncoder().encode(request) else {
            return end(.notRelay)
        }
        let proof = HMAC<SHA256>.authenticationCode(for: Data("\(words[2])\n".utf8) + body, using: key).map { String(format: "%02x", $0) }.joined()
        connection.send(content: Data("\(proof) ".utf8) + body + Data("\n".utf8), completion: .idempotent)
        isSignedIn = true
    }

    /// Everything after this is from the person who joins. Returns the connection, and what is here already.
    func becomePassage() -> (NWConnection, Data) {
        isPassage = true
        isOver = true
        connection.stateUpdateHandler = nil
        return (connection, received)
    }

    private func end(_ problem: Problem) {
        guard !isOver else { return }
        close()
        didEnd(problem)
    }

    /// Sends what is left first.
    func finish() {
        isOver = true
        connection.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { [connection] _ in connection.cancel() })
    }

    func close() {
        isOver = true
        connection.cancel()
    }
}

/// Connects one person who comes through the relay with a listener of their own, which only this Mac can reach. Network
/// can only be the server side of an encrypted connection for one that comes in.
@MainActor
private final class RelayPassage {
    var didAccept: (NWConnection) -> Void = { _ in }
    var didEnd: () -> Void = {}
    private(set) var isConnected = false

    private let line: RelayLine
    private let parameters: NWParameters
    private var listener: NWListener?
    private var isOver = false
    private var openWays = 2

    init(_ line: RelayLine, _ parameters: NWParameters) {
        self.line = line
        self.parameters = parameters
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            MainActor.assumeIsolated {
                if let self, !self.isConnected { self.close() }
            }
        }
    }

    func wasTaken() {
        guard !isOver, listener == nil else { return }
        let (outside, data) = line.becomePassage()
        ends = [outside]
        parameters.requiredInterfaceType = .loopback
        guard let listener = try? NWListener(using: parameters, on: .any) else { return close() }
        self.listener = listener
        listener.newConnectionHandler = { [weak self] connection in
            MainActor.assumeIsolated {
                guard let self, !self.isOver, self.listener != nil else { return connection.cancel() }
                self.listener?.cancel()
                self.listener = nil
                self.didAccept(connection)
            }
        }
        listener.stateUpdateHandler = { [weak self, weak listener] state in
            MainActor.assumeIsolated {
                guard let self, !self.isOver else { return }
                switch state {
                case .ready:
                    if let port = listener?.port, self.ends.count == 1 { self.connect(outside, data, port) }
                case .failed, .waiting: self.close()
                default: break
                }
            }
        }
        listener.start(queue: .main)
    }

    /// The two connections
    private var ends: [NWConnection] = []

    private func connect(_ outside: NWConnection, _ data: Data, _ port: NWEndpoint.Port) {
        let inside = NWConnection(host: "127.0.0.1", port: port, using: SharingNetwork.plainParameters(isOnThisMacOnly: true))
        ends.append(inside)
        inside.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                guard let self, !self.isOver else { return }
                switch state {
                case .ready:
                    self.isConnected = true
                    if !data.isEmpty { inside.send(content: data, completion: .idempotent) }
                    self.pass(from: outside, to: inside)
                    self.pass(from: inside, to: outside)
                case .failed, .waiting: self.close()
                default: break
                }
            }
        }
        inside.start(queue: .main)
    }

    /// Reads more only after the last part has gone out, so nothing piles up. Holds itself until the end.
    private func pass(from one: NWConnection, to other: NWConnection) {
        one.receive(minimumIncompleteLength: 1, maximumLength: 1 << 18) { data, _, isComplete, error in
            MainActor.assumeIsolated {
                if self.isOver { return }
                if error != nil { return self.close() }
                guard let data, !data.isEmpty else {
                    if isComplete { self.endWay(to: other) } else { self.pass(from: one, to: other) }
                    return
                }
                other.send(content: data, completion: .contentProcessed { error in
                    MainActor.assumeIsolated {
                        if self.isOver { return }
                        if error != nil { return self.close() }
                        if isComplete { self.endWay(to: other) } else { self.pass(from: one, to: other) }
                    }
                })
            }
        }
    }

    private func endWay(to other: NWConnection) {
        openWays -= 1
        other.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in
            MainActor.assumeIsolated { if self.openWays == 0 { self.close() } }
        })
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { MainActor.assumeIsolated { self.close() } }
    }

    func close() {
        guard !isOver else { return }
        isOver = true
        listener?.cancel()
        listener = nil
        line.close()
        ends.forEach { $0.cancel() }
        ends = []
        didEnd()
    }
}
