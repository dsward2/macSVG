//
//  SharingConnection.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import CryptoKit
import Foundation
import Network

// MARK: - Invitation

/// The code that a person needs to join a shared document, such as K7QF-2MXD-9TRA-HW3P. It is also the key for the
/// encrypted connection, so it is long: 80 random bits.
struct InvitationCode: Codable, Hashable, Sendable {
    /// Without letters and digits that look alike
    private static let characters = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
    private static let length = 16

    /// In groups of four
    let text: String

    init() {
        self.init(characters: (0..<Self.length).map { _ in Self.characters.randomElement()! })
    }

    /// Accepts small letters, and any spaces and dashes. Nil if it is not a code.
    init?(typed: String) {
        let characters = typed.uppercased().filter { $0.isLetter || $0.isNumber }
        guard characters.count == Self.length, characters.allSatisfy(Self.characters.contains) else { return nil }
        self.init(characters: Array(characters))
    }

    private init(characters: [Character]) {
        text = stride(from: 0, to: Self.length, by: 4).map { String(characters[$0..<$0 + 4]) }.joined(separator: "-")
    }

    fileprivate var key: Data {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: Data(text.utf8)), salt: Data("macSVG sharing".utf8),
                               info: Data("connection key 1".utf8), outputByteCount: 32).withUnsafeBytes { Data($0) }
    }
}

/// Everything that someone needs to join, as a link: `macsvg://join?code=…&name=…&at=192.168.1.20:50123`
struct SharingInvitation: Hashable, Sendable {
    static let scheme = "macsvg"
    private static let largestNumberOfAddresses = 8

    var code: InvitationCode
    /// The name of the Mac in the list
    var name: String
    /// Such as `192.168.1.20:50123`. The first one that answers is used.
    var addresses: [String]

    init(code: InvitationCode, name: String, addresses: [String]) {
        self.code = code
        self.name = name
        self.addresses = Array(addresses.prefix(Self.largestNumberOfAddresses))
    }

    /// Nil if it is not an invitation. Any web page can have such a link, so do not connect before the person agrees.
    init?(link: String) {
        let link = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard link.utf8.count <= 2000, let parts = URLComponents(string: link), parts.scheme?.lowercased() == Self.scheme,
              parts.host?.lowercased() == "join", let items = parts.queryItems,
              let code = items.first(where: { $0.name == "code" })?.value.flatMap(InvitationCode.init(typed:)) else { return nil }
        let addresses = items.filter { $0.name == "at" }.compactMap(\.value)
        // Numbers only, because nobody looks at them
        guard addresses.allSatisfy({ SharingNetwork.endpoint(address: $0, allowsNames: false) != nil }),
              addresses.count <= Self.largestNumberOfAddresses else { return nil }
        let name = items.first { $0.name == "name" }?.value ?? ""
        guard !(name.isEmpty && addresses.isEmpty) else { return nil }
        self.init(code: code, name: name, addresses: addresses)
    }

    var url: URL {
        var parts = URLComponents()
        parts.scheme = Self.scheme
        parts.host = "join"
        parts.queryItems = [URLQueryItem(name: "code", value: code.text), URLQueryItem(name: "name", value: name)]
            + addresses.map { URLQueryItem(name: "at", value: $0) }
        // URLComponents leaves + as it is, and some apps make a space of it
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacing("+", with: "%2B")
        return parts.url!
    }

    /// `usesBonjour` also finds the Mac by its name, such as after its address has changed.
    func endpoints(usesBonjour: Bool) -> [NWEndpoint] {
        let named: [NWEndpoint] = usesBonjour && !name.isEmpty && name.utf8.count <= 63
            ? [.service(name: name, type: SharingNetwork.bonjourType, domain: "local", interface: nil)] : []
        return named + addresses.compactMap { SharingNetwork.endpoint(address: $0, allowsNames: false) }
    }
}

// MARK: - Network settings

enum SharingNetwork {
    static let bonjourType = "_macsvg._tcp"
    /// How long someone whose connection is lost can come back without asking again. A Mac can need more than a minute
    /// to find its network again, and people work offline for a day.
    static let timeToReturn = 86400.0

    /// Both Macs prove that they know the code, without sending it. Each connection has keys of its own (ECDHE), so
    /// someone who learns the code later still cannot read what they recorded. TLS 1.3 has no such codes on macOS.
    private static let cipherSuite: UInt16 = 0xCCAC     // TLS_ECDHE_PSK_WITH_CHACHA20_POLY1305_SHA256

    /// `isOnThisMacOnly` is for tests. macOS does not ask for permission then, except for Bonjour.
    static func parameters(code: InvitationCode, isOnThisMacOnly: Bool) -> NWParameters {
        parameters(keys: [(code.key, Data("macSVG".utf8))], isOnThisMacOnly: isOnThisMacOnly)
    }

    /// Also lets those come back who have a ticket, but do not know that there is a new code.
    static func parameters(code: InvitationCode, tickets: [Data], isOnThisMacOnly: Bool) -> NWParameters {
        parameters(keys: [(code.key, Data("macSVG".utf8))] + tickets.map(key), isOnThisMacOnly: isOnThisMacOnly)
    }

    static func parameters(ticket: Data, isOnThisMacOnly: Bool) -> NWParameters {
        parameters(keys: [key(ticket)], isOnThisMacOnly: isOnThisMacOnly)
    }

    /// The name of the key is not secret, and does not tell the ticket.
    private static func key(_ ticket: Data) -> (key: Data, name: Data) {
        func derive(_ info: String, _ count: Int) -> Data {
            HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: ticket), salt: Data("macSVG sharing".utf8),
                                   info: Data(info.utf8), outputByteCount: count).withUnsafeBytes { Data($0) }
        }
        let name = derive("ticket name 1", 12).map { String(format: "%02x", $0) }.joined()
        return (derive("ticket key 1", 32), Data("macSVG-\(name)".utf8))
    }

    private static func parameters(keys: [(key: Data, name: Data)], isOnThisMacOnly: Bool) -> NWParameters {
        let tls = NWProtocolTLS.Options()
        let options = tls.securityProtocolOptions
        for (key, name) in keys { sec_protocol_options_add_pre_shared_key(options, key.dispatchData, name.dispatchData) }
        if let suite = tls_ciphersuite_t(rawValue: cipherSuite) { sec_protocol_options_append_tls_ciphersuite(options, suite) }
        sec_protocol_options_set_min_tls_protocol_version(options, .TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(options, .TLSv12)

        let parameters = NWParameters(tls: tls, tcp: tcpOptions)
        configure(parameters, isOnThisMacOnly: isOnThisMacOnly)
        return parameters
    }

    /// For the connection to a relay. What the two Macs send is encrypted in it.
    static func plainParameters(isOnThisMacOnly: Bool) -> NWParameters {
        let parameters = NWParameters(tls: nil, tcp: tcpOptions)
        configure(parameters, isOnThisMacOnly: isOnThisMacOnly)
        return parameters
    }

    /// Finds out within about 15 seconds that the other Mac is gone
    private static var tcpOptions: NWProtocolTCP.Options {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 5
        tcp.keepaliveInterval = 3
        tcp.keepaliveCount = 3
        tcp.connectionTimeout = 10
        return tcp
    }

    static func browserParameters(isOnThisMacOnly: Bool) -> NWParameters {
        let parameters = NWParameters.tcp
        configure(parameters, isOnThisMacOnly: isOnThisMacOnly)
        return parameters
    }

    private static func configure(_ parameters: NWParameters, isOnThisMacOnly: Bool) {
        parameters.includePeerToPeer = false
        // Not acceptLocalOnly: that would refuse people on a VPN. The code and the owner keep others out.
        if isOnThisMacOnly { parameters.requiredInterfaceType = .loopback }
    }

    /// The system could agree on another cipher suite, without the temporary keys or even without a code.
    fileprivate static func isSecure(_ connection: NWConnection) -> Bool {
        guard let tls = connection.metadata(definition: NWProtocolTLS.definition) as? NWProtocolTLS.Metadata else { return false }
        return sec_protocol_metadata_get_negotiated_tls_ciphersuite(tls.securityProtocolMetadata).rawValue == cipherSuite
    }

    /// Such as `192.168.1.20:50123`, `[fe80::1%en0]:50123`, or `my-mac.local:50123`
    static func endpoint(address: String, allowsNames: Bool = true) -> NWEndpoint? {
        let address = address.trimmingCharacters(in: .whitespaces)
        guard let colon = address.lastIndex(of: ":"), let number = UInt16(address[address.index(after: colon)...]), number > 0,
              let port = NWEndpoint.Port(rawValue: number) else { return nil }
        var host = String(address[..<colon])
        if host.hasPrefix("["), host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) } else if host.contains(":") { return nil }
        guard !host.isEmpty, !host.contains(where: \.isWhitespace) else { return nil }
        guard allowsNames || IPv4Address(host) != nil || IPv6Address(host) != nil else { return nil }
        return .hostPort(host: NWEndpoint.Host(host), port: port)
    }

    /// Names come from other people, and appear in windows.
    static func displayName(_ name: String) -> String {
        let allowed = name.unicodeScalars.map { scalar -> Character in
            switch scalar.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator, .surrogate, .unassigned, .privateUse: " "
            default: Character(scalar)
            }
        }
        let words = String(allowed).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return words.isEmpty ? "Someone" : String(String.UnicodeScalarView(words.unicodeScalars.prefix(60)))
    }
}

private extension Data {
    var dispatchData: __DispatchData { withUnsafeBytes { DispatchData(bytes: $0) } as __DispatchData }
}

// MARK: - Messages

/// The first message of the person who wants to join. Newer versions of macSVG must keep the present fields.
struct SharingRequest: Codable, Hashable, Sendable {
    /// Changes when older versions could not understand the messages anymore
    static let currentFormat = 4

    var format = currentFormat
    var name: String
    /// After a lost connection: what the answer to the first request contained
    var ticket: Data?
}

/// The answer. Newer versions of macSVG must keep the present fields.
struct SharingAnswer: Codable, Hashable, Sendable {
    enum Result: String, Codable, Sendable { case accepted, declined, full, otherFormat, ended }

    var format = SharingRequest.currentFormat
    /// A `Result`
    var result: String
    var title: String?
    var mayEdit: Bool?
    var ticket: Data?
}

/// Everything after the answer
enum SharingPacket: Codable, Sendable {
    case message(SharingMessage)
    /// There is a new code. It is needed to connect again.
    case code(InvitationCode)
    case mayEdit(Bool)
    case goodbye(Goodbye)

    enum Goodbye: String, Codable, Sendable { case left, removed, ended, tooLarge }
}

// MARK: - Connection

/// Sends and receives JSON messages, each after its length. Calls everything on the main thread.
///
/// Those who have joined also send an empty message every two seconds. TCP alone can take minutes to notice that the
/// other Mac is gone, and after an interruption it waits longer and longer before it sends again.
final class SharingConnection: @unchecked Sendable {
    enum Problem: Error, Hashable {
        case wrongCode, notAllowed, unreachable, lost, notSecure, badMessage
        /// Before it was encrypted. A router can do that when the Mac behind it is not there, so it does not mean a wrong code.
        case closed
    }

    @MainActor var didConnect: () -> Void = {}
    @MainActor var didReceive: (Data) -> Void = { _ in }
    /// Only once, and not after `close()`
    @MainActor var didEnd: (Problem) -> Void = { _ in }
    /// A message was not sent, because it is larger than `largestMessage`.
    @MainActor var didRefuseToSend: () -> Void = {}

    /// The largest message from someone who may join, and from someone who may not yet
    static let largestMessage = 100 << 20
    static let largestRequest = 4096
    /// A message of this size can take a while on a slow network.
    static let largeMessage = 1 << 14
    static let timeBetweenSignals = 2.0
    static let longestSilence = 6.0

    private let connection: NWConnection
    private let queue = DispatchQueue(label: "com.arkphone.macSVG.sharing")
    // Only used on the queue
    private var largest = SharingConnection.largestRequest
    private var isConnected = false
    private var bytesUnsent = 0
    private var lastReceived = DispatchTime.now()
    /// The main thread has a message. Nothing else is received until it is done.
    private var isDelivering = false
    private var signals: DispatchSourceTimer?
    private let timeToConnect: Double
    // Only used on the main thread
    @MainActor private var isOver = false
    /// Part of a large message is here, or the receiver has not seen it yet.
    @MainActor private(set) var isReceivingLargeMessage = false

    /// `host` is the address of the other Mac, if it is connected through a relay.
    init(_ connection: NWConnection, timeToConnect: Double = 15, host: NWEndpoint.Host? = nil) {
        self.connection = connection
        relayedHost = host
        self.timeToConnect = timeToConnect
    }

    deinit { signals?.cancel() }

    private let relayedHost: NWEndpoint.Host?

    /// The address of the other Mac
    var host: NWEndpoint.Host? {
        if let relayedHost { return relayedHost }
        guard case let .hostPort(host, _) = connection.endpoint else { return nil }
        return host
    }

    @MainActor func start() {
        connection.stateUpdateHandler = { [weak self] in self?.stateDidChange($0) }
        connection.start(queue: queue)
        // Also for someone who connects and then says nothing
        queue.asyncAfter(deadline: .now() + timeToConnect) { [weak self] in
            guard let self, !isConnected else { return }
            end(.unreachable)
        }
    }

    /// Allows large messages, after the owner has agreed.
    func allowLargeMessages() {
        queue.async { self.largest = Self.largestMessage }
    }

    /// Finds out from now on when the other Mac is silent. Both have to call this.
    func startSignals() {
        queue.async { [self] in
            guard signals == nil else { return }
            lastReceived = .now()
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + Self.timeBetweenSignals, repeating: Self.timeBetweenSignals)
            timer.setEventHandler { [weak self] in self?.signal() }
            signals = timer
            timer.resume()
        }
    }

    private func signal() {
        if !isDelivering, Double(DispatchTime.now().uptimeNanoseconds - lastReceived.uptimeNanoseconds) / 1e9 > Self.longestSilence {
            return end(.lost)
        }
        // A long message on its way says enough
        if bytesUnsent == 0 { sendFrame(Data()) }
    }

    /// `canBeLost` is for messages that come again if they are missing. They are left out if the network is too slow.
    func send(_ message: some Encodable & Sendable, canBeLost: Bool = false) {
        queue.async { [self] in
            if canBeLost && bytesUnsent > 1 << 20 { return }
            guard let body = try? JSONEncoder().encode(message), body.count <= Self.largestMessage else {
                NSLog("A message of a shared document is too large.")
                return onMain { $0.didRefuseToSend() }
            }
            sendFrame(body)
        }
    }

    private func sendFrame(_ body: Data) {
        var data = withUnsafeBytes(of: UInt32(body.count).bigEndian) { Data($0) }
        data.append(body)
        let count = data.count
        bytesUnsent += count
        connection.send(content: data, completion: .contentProcessed { [weak self] _ in self?.bytesUnsent -= count })
    }

    /// Sends what is left first. No more messages arrive.
    @MainActor func close() {
        isOver = true
        queue.async { [self] in
            signals?.cancel()
            connection.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { [connection] _ in
                connection.cancel()
            })
            // The other Mac could be gone
            queue.asyncAfter(deadline: .now() + 5) { [connection] in connection.cancel() }
        }
    }

    // MARK: on the queue

    private func stateDidChange(_ state: NWConnection.State) {
        switch state {
        case .ready:
            guard SharingNetwork.isSecure(connection) else { return end(.notSecure) }
            isConnected = true
            onMain { $0.didConnect() }
            receiveLength()
        case let .waiting(error), let .failed(error):
            if isConnected { return end(.lost) }
            switch error {
            case .tls(errSSLClosedGraceful), .tls(errSSLClosedAbort), .tls(errSSLClosedNoNotify): end(.closed)
            case .tls: end(.wrongCode)
            case _ where connection.currentPath?.unsatisfiedReason == .localNetworkDenied: end(.notAllowed)
            // It can still work, such as after someone has answered the question of macOS about the local network
            case .posix(.ENETDOWN), .posix(.ENETUNREACH), .posix(.EHOSTUNREACH), .dns: if case .failed = state { end(.unreachable) }
            default: end(.unreachable)
            }
        default:
            break
        }
    }

    private func receiveLength() {
        connection.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] data, _, _, _ in
            guard let self else { return }
            guard let data, data.count == 4 else { return end(.lost) }
            lastReceived = .now()
            let length = data.reduce(0) { $0 << 8 | Int($1) }
            if length == 0, largest == Self.largestMessage { return receiveLength() }     // only a signal
            guard length > 0, length <= largest else { return end(.badMessage) }
            if length >= Self.largeMessage { onMain { $0.isReceivingLargeMessage = true } }
            receive(length, after: Data())
        }
    }

    private func receive(_ missing: Int, after start: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: min(missing, 1 << 18)) { [weak self] data, _, _, _ in
            guard let self else { return }
            guard let data, !data.isEmpty else { return end(.lost) }
            lastReceived = .now()
            var body = start
            body.append(data)
            if data.count < missing { return receive(missing - data.count, after: body) }
            // The next one only after this one is done, so that they cannot pile up
            isDelivering = true
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if !self.isOver { self.didReceive(body) }
                    self.isReceivingLargeMessage = false
                }
                self.queue.async {
                    self.isDelivering = false
                    self.lastReceived = .now()
                    self.receiveLength()
                }
            }
        }
    }

    private func end(_ problem: Problem) {
        signals?.cancel()
        connection.cancel()
        onMain {
            $0.isOver = true
            $0.didEnd(problem)
        }
    }

    private func onMain(_ action: @escaping @MainActor (SharingConnection) -> Void) {
        DispatchQueue.main.async { MainActor.assumeIsolated { if !self.isOver { action(self) } } }
    }
}
