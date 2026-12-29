//
//  SharingSession.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import Foundation
import Network
import Observation

// MARK: - The one who shares

/// Announces a shared document on the local network, and lets people in after the owner has agreed.
@MainActor
@Observable
final class SharingHost {
    enum Status: Hashable {
        case starting
        case ready(port: UInt16)
        case failed(String)
        case ended
    }

    struct Person: Identifiable, Hashable {
        enum State: Hashable { case asking, joined, away }

        let id: String
        let name: String
        fileprivate(set) var state = State.asking
        fileprivate(set) var mayEdit = false
        /// The address, if the person asks from the internet
        fileprivate(set) var internetAddress: String?
        fileprivate var host: NWEndpoint.Host?
    }

    /// How people on the internet can reach this Mac
    enum InternetWay: Hashable {
        case none
        /// The router opens a port.
        case router
        /// The person has set up the router for `fixedPort`. An empty address is asked from the router.
        case manual(address: String)
        /// Everyone connects to a relay. No port is open on this side.
        case relay(address: String, key: String)
    }

    var usesRelay: Bool { if case .relay = internetWay { true } else { false } }

    enum InternetStatus: Hashable {
        case off, asking
        /// Such as `203.0.113.5:50123`
        case open(String)
        case failed(String)
    }

    static let largestNumberOfPeople = 5

    private(set) var status = Status.starting
    private(set) var internetWay = InternetWay.none
    private(set) var internetStatus = InternetStatus.off
    private(set) var code = InvitationCode()
    private(set) var people: [Person] = []
    /// Why someone could not stay, for the owner
    private(set) var problem: String?
    let name: String
    /// The name in the list. It is different if another Mac has the same name.
    private(set) var announcedName: String

    /// What people see after joining
    @ObservationIgnored var title: () -> String = { "" }
    @ObservationIgnored var didAsk: (Person) -> Void = { _ in }
    @ObservationIgnored var didJoin: (Person) -> Void = { _ in }
    @ObservationIgnored var didChange: (Person) -> Void = { _ in }
    @ObservationIgnored var didLeave: (Person) -> Void = { _ in }
    @ObservationIgnored var didReceive: (SharingMessage, _ from: String) -> Void = { _, _ in }

    /// How long someone can be away after a lost connection
    @ObservationIgnored var timeToReturn = SharingNetwork.timeToReturn
    /// If not, others need the address.
    @ObservationIgnored var isAnnounced = true
    /// Nil for any free port
    @ObservationIgnored var fixedPort: UInt16?
    @ObservationIgnored var makeRouterPort: () -> RouterPort = { RouterPort() }

    @ObservationIgnored private let isOnThisMacOnly: Bool
    @ObservationIgnored private var listener: NWListener?
    @ObservationIgnored private var connections: [String: SharingConnection] = [:]
    @ObservationIgnored private var tickets: [String: Data] = [:]
    /// How often each person was lost, so that an old timer does not remove someone who is lost again
    @ObservationIgnored private var losses: [String: Int] = [:]
    /// Connected, but the request has not come yet
    @ObservationIgnored private var strangers: [ObjectIdentifier: SharingConnection] = [:]
    @ObservationIgnored private var attempts = SharingAttempts()
    @ObservationIgnored private var routerPort: RouterPort?
    @ObservationIgnored private var relay: SharingRelay?
    /// The fixed ports of all documents
    private static var portsInUse: Set<UInt16> = []
    @ObservationIgnored private var portInUse: UInt16?
    /// Right after the end of sharing, the system can still need a moment to release the fixed port.
    @ObservationIgnored private var attemptsWithFixedPort = 3

    init(name: String, isOnThisMacOnly: Bool = false) {
        self.name = SharingNetwork.displayName(name)
        announcedName = self.name
        self.isOnThisMacOnly = isOnThisMacOnly
    }

    // MARK: listening

    func start() {
        guard let fixedPort, let port = NWEndpoint.Port(rawValue: fixedPort) else { return listen(on: .any) }
        guard Self.portsInUse.insert(fixedPort).inserted else {
            status = .failed("Another document is shared with port \(String(fixedPort)) already. Choose another port.")
            return
        }
        portInUse = fixedPort
        listen(on: port)
    }

    private func listen(on port: NWEndpoint.Port) {
        let parameters = SharingNetwork.parameters(code: code, tickets: Array(tickets.values), isOnThisMacOnly: isOnThisMacOnly)
        parameters.allowLocalEndpointReuse = port != .any
        guard let listener = try? NWListener(using: parameters, on: port) else {
            status = .failed("macSVG cannot accept connections.")
            return
        }
        if isAnnounced { listener.service = NWListener.Service(name: name, type: SharingNetwork.bonjourType) }
        listener.stateUpdateHandler = { [weak self, weak listener] state in
            MainActor.assumeIsolated {
                guard let self, let listener, listener === self.listener else { return }
                switch state {
                case .ready:
                    self.status = .ready(port: listener.port?.rawValue ?? 0)
                    self.attemptsWithFixedPort = 3
                    self.updateInternet()
                case let .failed(error), let .waiting(error):
                    if self.fixedPort != nil {      // the router uses this one, so another one would not help
                        listener.cancel()
                        self.listener = nil
                        self.attemptsWithFixedPort -= 1
                        if self.attemptsWithFixedPort > 0 {
                            self.status = .starting
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                                MainActor.assumeIsolated {
                                    guard let self, self.listener == nil, self.status == .starting else { return }
                                    self.listen(on: port)
                                }
                            }
                            return
                        }
                        self.releasePort()
                        self.status = .failed("macSVG cannot use port \(port). Another app may be using it (\(error.localizedDescription)).")
                    } else if port != .any {       // someone else could have the port now
                        listener.cancel()
                        self.listen(on: .any)
                    } else {
                        self.status = .failed("macSVG cannot accept connections (\(error.localizedDescription)).")
                    }
                default: break
                }
            }
        }
        listener.serviceRegistrationUpdateHandler = { [weak self] change in
            guard case let .add(.service(name, _, _, _)) = change else { return }
            MainActor.assumeIsolated { self?.announcedName = name }
        }
        listener.newConnectionHandler = { [weak self, weak listener] connection in
            MainActor.assumeIsolated {
                guard let self, let listener, listener === self.listener else { return connection.cancel() }
                self.accept(connection)
            }
        }
        self.listener = listener
        listener.start(queue: .main)
    }

    /// The old code does not work anymore. Those who have joined stay.
    func makeNewCode() {
        guard let old = listener, status != .ended else { return }
        code = InvitationCode()
        for (id, connection) in connections where person(id)?.state == .joined { connection.send(SharingPacket.code(code)) }
        let port = old.port ?? .any
        listener = nil
        status = .starting
        old.newConnectionHandler = nil
        old.stateUpdateHandler = { [weak self] state in
            guard case .cancelled = state else { return }
            MainActor.assumeIsolated {
                guard let self, self.listener == nil, self.status == .starting else { return }
                self.listen(on: port)
            }
        }
        old.cancel()
    }

    // MARK: internet

    func setInternetWay(_ way: InternetWay) {
        guard way != internetWay else { return }
        internetWay = way
        routerPort?.stop()
        routerPort = nil
        relay?.stop()
        relay = nil
        openPort = nil
        internetStatus = .off
        updateInternet()
    }

    /// The port that the router was asked for
    @ObservationIgnored private var openPort: UInt16?

    private func updateInternet() {
        guard case let .ready(port) = status, internetWay != .none, openPort != port else { return }
        // It does not use the port of this Mac
        if case let .relay(address, key) = internetWay { return relay == nil ? startRelay(address, key) : () }
        openPort = port
        routerPort?.stop()
        routerPort = nil
        var asksForAddressOnly = false
        if case let .manual(address) = internetWay {
            let address = address.trimmingCharacters(in: .whitespaces)
            if !address.isEmpty {
                internetStatus = Self.outsideAddress(address, port: port).map { .open($0) } ?? .failed("“\(address)” is not an address.")
                return
            }
            asksForAddressOnly = true
        }
        let router = makeRouterPort()
        routerPort = router
        router.didChange = { [weak self, weak router] state in
            guard let self, let router, router === self.routerPort else { return }
            self.internetStatus = switch state {
            case .asking: .asking
            case let .open(address, outsidePort): .open("\(address):\(outsidePort ?? port)")
            case .failed where asksForAddressOnly: .failed("The router did not say its internet address. Stop sharing, and type the address.")
            case let .failed(reason): .failed(reason)
            }
        }
        router.start(port: asksForAddressOnly ? nil : port)
    }

    private func startRelay(_ address: String, _ key: String) {
        let relay = SharingRelay(address: address, key: key, isOnThisMacOnly: isOnThisMacOnly)
        self.relay = relay
        relay.didChange = { [weak self, weak relay] state in
            guard let self, let relay, relay === self.relay else { return }
            self.internetStatus = switch state {
            case .asking: .asking
            case let .open(address): .open(address)
            case let .failed(reason, _): .failed(reason)
            }
        }
        relay.parameters = { [weak self] in
            guard let self, self.status != .ended else { return nil }
            return SharingNetwork.parameters(code: self.code, tickets: Array(self.tickets.values), isOnThisMacOnly: true)
        }
        relay.didAccept = { [weak self] connection, host in
            // Without an address, limits would count everyone together with those on this Mac
            if let self { self.accept(connection, relayedFrom: host ?? .name("relay", nil)) } else { connection.cancel() }
        }
        relay.start()
    }

    /// What someone has typed, with the port if there is none. Nil if it is not an address.
    static func outsideAddress(_ typed: String, port: UInt16) -> String? {
        let typed = typed.trimmingCharacters(in: .whitespaces)
        let candidates = IPv6Address(typed) != nil ? ["[\(typed)]:\(port)"] : [typed, "\(typed):\(port)"]
        return candidates.first { SharingNetwork.endpoint(address: $0) != nil }
    }

    private func releasePort() {
        if let portInUse { Self.portsInUse.remove(portInUse) }
        portInUse = nil
    }

    // MARK: people

    private func accept(_ connection: NWConnection, relayedFrom host: NWEndpoint.Host? = nil) {
        let new = SharingConnection(connection, timeToConnect: 8, host: host)
        guard status != .ended, attempts.begin(from: new.host) else { return connection.cancel() }
        accept(new)
    }

    private func accept(_ connection: SharingConnection) {
        let key = ObjectIdentifier(connection)
        strangers[key] = connection
        let host = connection.host
        connection.didReceive = { [weak self, weak connection] data in
            guard let self, let connection else { return }
            self.forgetStranger(key, host)
            self.receiveRequest(data, from: connection)
        }
        connection.didEnd = { [weak self] problem in
            // Not for a lost connection: someone with a bad network tries often
            if problem == .wrongCode || problem == .notSecure || problem == .badMessage { self?.attempts.didFail(.wrongCode, from: host) }
            self?.forgetStranger(key, host)
        }
        connection.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self, weak connection] in
            MainActor.assumeIsolated {
                guard let self, let connection, self.strangers[key] === connection else { return }
                self.forgetStranger(key, host)
                connection.close()
            }
        }
    }

    private func forgetStranger(_ key: ObjectIdentifier, _ host: NWEndpoint.Host?) {
        if strangers.removeValue(forKey: key) != nil { attempts.didEnd(from: host) }
    }

    private func receiveRequest(_ data: Data, from connection: SharingConnection) {
        func refuse(_ result: SharingAnswer.Result) {
            connection.send(SharingAnswer(result: result.rawValue))
            connection.close()
        }
        guard let request = try? JSONDecoder().decode(SharingRequest.self, from: data) else { return connection.close() }
        guard request.format == SharingRequest.currentFormat else { return refuse(.otherFormat) }

        if let ticket = request.ticket {
            // The same person again after a lost connection. This Mac may not have noticed the loss yet.
            guard let id = tickets.first(where: { $0.value == ticket })?.key else { return refuse(.ended) }
            connections[id]?.close()
            return join(id, connection)
        }
        guard people.count < Self.largestNumberOfPeople else {
            if people.contains(where: { $0.state == .away }) {
                problem = "“\(SharingNetwork.displayName(request.name))” could not join, because \(Self.largestNumberOfPeople) people have a place already. Remove someone who is offline to make room."
            }
            return refuse(.full)
        }
        problem = nil
        var person = Person(id: UUID().uuidString, name: SharingNetwork.displayName(request.name), host: connection.host)
        if SharingAddress.isPublic(connection.host) { person.internetAddress = SharingAttempts.address(connection.host) }
        people.append(person)
        connections[person.id] = connection
        connection.didReceive = { [weak self] _ in self?.remove(person.id, .removed) }     // nothing is allowed yet
        connection.didEnd = { [weak self] _ in self?.forget(person.id) }
        didAsk(person)
    }

    func accept(_ id: String, mayEdit: Bool) {
        guard let index = people.firstIndex(where: { $0.id == id && $0.state == .asking }), let connection = connections[id] else { return }
        people[index].mayEdit = mayEdit
        tickets[id] = Data((0..<32).map { _ in UInt8.random(in: 0...255) })
        join(id, connection)
    }

    func decline(_ id: String) {
        guard let person = person(id), person.state == .asking else { return }
        if status != .ended { attempts.didFail(.declined, from: person.host) }
        connections[id]?.send(SharingAnswer(result: SharingAnswer.Result.declined.rawValue))
        connections[id]?.close()
        forget(id)
    }

    func setMayEdit(_ mayEdit: Bool, for id: String) {
        guard let index = people.firstIndex(where: { $0.id == id && $0.state != .asking }), people[index].mayEdit != mayEdit else { return }
        people[index].mayEdit = mayEdit
        connections[id]?.send(SharingPacket.mayEdit(mayEdit))
        didChange(people[index])
    }

    /// The person cannot come back with the same code.
    func remove(_ id: String) {
        remove(id, .removed)
        makeNewCode()
    }

    /// Everyone keeps a copy.
    func end() {
        guard status != .ended else { return }
        for person in people { person.state == .asking ? decline(person.id) : remove(person.id, .ended) }
        strangers.values.forEach { $0.close() }
        strangers = [:]
        listener?.cancel()
        listener = nil
        setInternetWay(.none)
        releasePort()
        status = .ended
    }

    private func remove(_ id: String, _ reason: SharingPacket.Goodbye) {
        connections[id]?.send(SharingPacket.goodbye(reason))
        connections[id]?.close()
        forget(id)
    }

    private func forget(_ id: String) {
        guard let index = people.firstIndex(where: { $0.id == id }) else { return }
        let person = people.remove(at: index)
        connections[id] = nil
        tickets[id] = nil
        losses[id] = nil
        if person.state != .asking { didLeave(person) }
    }

    private func person(_ id: String) -> Person? { people.first { $0.id == id } }

    private func join(_ id: String, _ connection: SharingConnection) {
        guard let index = people.firstIndex(where: { $0.id == id }) else { return }
        let isBack = people[index].state != .asking
        people[index].state = .joined
        connections[id] = connection
        connection.didReceive = { [weak self] in self?.receivePacket($0, from: id) }
        connection.didEnd = { [weak self, weak connection] problem in
            guard let self, let connection, connection === self.connections[id] else { return }
            if problem == .badMessage { self.remove(id, .removed) } else { self.didLose(id) }
        }
        connection.didRefuseToSend = { [weak self, weak connection] in
            guard let self, let connection, connection === self.connections[id], let person = self.person(id) else { return }
            self.remove(id, .tooLarge)
            self.problem = "The document is too large for “\(person.name)” to receive it."
        }
        connection.allowLargeMessages()
        connection.send(SharingAnswer(result: SharingAnswer.Result.accepted.rawValue, title: title(),
                                      mayEdit: people[index].mayEdit, ticket: tickets[id]))
        connection.startSignals()
        // It can have changed while the person was away
        if isBack { connection.send(SharingPacket.code(code)) } else { didJoin(people[index]) }
    }

    private func didLose(_ id: String) {
        guard let index = people.firstIndex(where: { $0.id == id }) else { return }
        connections[id] = nil
        people[index].state = .away
        let loss = losses[id, default: 0] + 1
        losses[id] = loss
        DispatchQueue.main.asyncAfter(deadline: .now() + timeToReturn) { [weak self] in
            MainActor.assumeIsolated {
                // Not if the person came back, even if that connection is lost again too
                guard let self, self.person(id)?.state == .away, self.losses[id] == loss else { return }
                self.forget(id)
            }
        }
    }

    // MARK: messages

    func send(_ message: SharingMessage, to id: String) {
        guard person(id)?.state == .joined else { return }
        connections[id]?.send(SharingPacket.message(message), canBeLost: true)
    }

    private func receivePacket(_ data: Data, from id: String) {
        guard let packet = try? JSONDecoder().decode(SharingPacket.self, from: data) else { return remove(id, .removed) }
        switch packet {
        case let .message(message): didReceive(message, id)
        case .goodbye:
            connections[id]?.close()
            forget(id)
        case .code, .mayEdit: break
        }
    }
}

// MARK: - The one who joins

/// The connection to a shared document of someone else.
@MainActor
@Observable
final class SharingGuest {
    enum Status: Hashable {
        case connecting
        /// The owner has to agree
        case asking
        case joined
        /// The connection was lost, and macSVG tries again
        case returning
        /// With a reason for the person
        case ended(String)
    }

    private(set) var status = Status.connecting
    private(set) var mayEdit = false
    private(set) var title = ""
    var isReceivingLargeMessage: Bool { connection?.isReceivingLargeMessage ?? false }

    /// Only the first time
    @ObservationIgnored var didJoin: () -> Void = {}
    @ObservationIgnored var didReceive: (SharingMessage) -> Void = { _ in }
    /// Not after `leave()`
    @ObservationIgnored var didEnd: (String) -> Void = { _ in }
    /// The connection was lost, or is back, or `mayEdit` has changed
    @ObservationIgnored var didChangeConnection: () -> Void = {}

    @ObservationIgnored var timeToReturn = SharingNetwork.timeToReturn
    @ObservationIgnored var timeBetweenAttempts = 1.0

    @ObservationIgnored private let endpoints: [NWEndpoint]
    @ObservationIgnored private let name: String
    @ObservationIgnored private let isOnThisMacOnly: Bool
    @ObservationIgnored private var code: InvitationCode
    @ObservationIgnored private var ticket: Data?
    @ObservationIgnored private var connection: SharingConnection?
    /// One for each endpoint, until the first one is connected
    @ObservationIgnored private var attempts: [SharingConnection] = []
    @ObservationIgnored private var problems: [SharingConnection.Problem] = []
    @ObservationIgnored private var lostSince: Date?
    /// There can be a new code since the connection was lost. The ticket is a key too then.
    @ObservationIgnored private var usesTicketAsKey = false
    /// How often in a row the other Mac did not accept the code or the ticket
    @ObservationIgnored private var refusals = 0

    /// All endpoints are the same Mac. The first one that answers is used.
    init(_ endpoints: [NWEndpoint], code: InvitationCode, name: String, isOnThisMacOnly: Bool = false) {
        self.endpoints = endpoints
        self.code = code
        self.name = name
        self.isOnThisMacOnly = isOnThisMacOnly
    }

    func start() {
        problems = []
        attempts = endpoints.map { endpoint in
            let parameters = if let ticket, usesTicketAsKey {
                SharingNetwork.parameters(ticket: ticket, isOnThisMacOnly: isOnThisMacOnly)
            } else {
                SharingNetwork.parameters(code: code, isOnThisMacOnly: isOnThisMacOnly)
            }
            let connection = NWConnection(to: endpoint, using: parameters)
            // Someone who comes back should not wait for an attempt that began while there was no network
            return SharingConnection(connection, timeToConnect: ticket == nil ? 15 : 5)
        }
        for attempt in attempts {
            attempt.didConnect = { [weak self, weak attempt] in
                if let self, let attempt { self.didConnect(attempt) }
            }
            attempt.didEnd = { [weak self, weak attempt] problem in
                guard let self, let attempt, self.attempts.contains(where: { $0 === attempt }) else { return }
                self.attempts.removeAll { $0 === attempt }
                self.problems.append(problem)
                if self.attempts.isEmpty { self.didLose(self.mostUsefulProblem) }
            }
            attempt.start()
        }
        if attempts.isEmpty { end(Self.text(.unreachable)) }
    }

    private func didConnect(_ connection: SharingConnection) {
        guard attempts.contains(where: { $0 === connection }) else { return }
        for other in attempts where other !== connection { other.close() }
        attempts = []
        self.connection = connection
        connection.didReceive = { [weak self] in self?.receiveAnswer($0) }
        connection.didEnd = { [weak self] in self?.didLose($0) }
        connection.allowLargeMessages()
        connection.send(SharingRequest(name: name, ticket: ticket))
        if ticket == nil { status = .asking } else {
            // The answer to someone who comes back does not need a person
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self, weak connection] in
                MainActor.assumeIsolated {
                    guard let self, let connection, connection === self.connection, self.status == .returning else { return }
                    connection.close()
                    self.didLose(.lost)
                }
            }
        }
    }

    /// Another Mac can have one of the addresses, so a wrong code says more than one that is not reachable.
    private var mostUsefulProblem: SharingConnection.Problem {
        for problem in [SharingConnection.Problem.wrongCode, .notAllowed, .notSecure, .closed] where problems.contains(problem) { return problem }
        return problems.first ?? .unreachable
    }

    func leave() {
        if status == .joined { connection?.send(SharingPacket.goodbye(.left)) }
        disconnect()
        status = .ended("")
    }

    private func disconnect() {
        connection?.close()
        connection = nil
        attempts.forEach { $0.close() }
        attempts = []
    }

    func send(_ message: SharingMessage) {
        guard status == .joined else { return }
        connection?.send(SharingPacket.message(message), canBeLost: true)
    }

    private func end(_ reason: String) {
        disconnect()
        if case .ended = status { return }
        status = .ended(reason)
        didEnd(reason)
    }

    private func receiveAnswer(_ data: Data) {
        guard let answer = try? JSONDecoder().decode(SharingAnswer.self, from: data) else { return end(Self.text(.badMessage)) }
        switch SharingAnswer.Result(rawValue: answer.result) {
        case .accepted:
            guard let ticket = answer.ticket else { return end(Self.text(.badMessage)) }
            let isBack = self.ticket != nil
            self.ticket = ticket
            title = SharingNetwork.displayName(answer.title ?? "")
            mayEdit = answer.mayEdit ?? false
            lostSince = nil
            usesTicketAsKey = false
            refusals = 0
            status = .joined
            connection?.didReceive = { [weak self] in self?.receivePacket($0) }
            connection?.startSignals()
            isBack ? didChangeConnection() : didJoin()
        case .declined: end("The owner of the document declined.")
        case .full: end("The largest number of people has joined already.")
        case .ended: end("The document is not shared with you anymore.")
        case .otherFormat:
            end(answer.format > SharingRequest.currentFormat ? "The other Mac has a newer version of macSVG. Update macSVG on this Mac."
                : "The other Mac has an older version of macSVG. It needs an update.")
        case nil: end(Self.text(.badMessage))
        }
    }

    private func receivePacket(_ data: Data) {
        guard let packet = try? JSONDecoder().decode(SharingPacket.self, from: data) else { return end(Self.text(.badMessage)) }
        switch packet {
        case let .message(message): didReceive(message)
        case let .code(code): self.code = code
        case let .mayEdit(mayEdit):
            self.mayEdit = mayEdit
            didChangeConnection()
        case .goodbye(.removed): end("The owner of the document has removed you.")
        case .goodbye(.tooLarge): end("The document is too large to share.")
        case .goodbye: end("The owner has stopped sharing the document.")
        }
    }

    private func didLose(_ problem: SharingConnection.Problem) {
        connection = nil
        guard ticket != nil, problem != .badMessage, problem != .notSecure else { return end(Self.text(problem)) }
        let since = lostSince ?? Date()
        lostSince = since
        guard Date().timeIntervalSince(since) < timeToReturn else { return end(Self.text(.lost)) }
        if status != .returning {
            status = .returning
            didChangeConnection()
        }
        if problem == .wrongCode {
            usesTicketAsKey.toggle()
            refusals += 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + timeToNextAttempt(since: since)) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.status == .returning, self.connection == nil, self.attempts.isEmpty else { return }
                self.start()
            }
        }
    }

    /// Less often after a while. Even less if the other Mac refuses, because it can be the wrong one, or not share the
    /// document anymore, and it ignores this address after ten times.
    private func timeToNextAttempt(since: Date) -> TimeInterval {
        if refusals >= 4 { return timeBetweenAttempts * 120 }
        return Date().timeIntervalSince(since) < 600 ? timeBetweenAttempts : timeBetweenAttempts * 10
    }

    private static func text(_ problem: SharingConnection.Problem) -> String {
        switch problem {
        case .wrongCode: "The invitation code is not right, or it is an old one."
        case .notAllowed: "macSVG may not use the local network. You can allow it in System Settings, under Privacy & Security > Local Network."
        case .unreachable: "The other Mac cannot be reached."
        case .closed: "The other Mac closed the connection. Check the invitation code, or try again later."
        case .lost: "The connection was lost."
        case .notSecure: "The connection is not secure, so macSVG has closed it."
        case .badMessage: "The other Mac sent something that macSVG does not understand."
        }
    }
}

// MARK: - Finding

/// The Macs on the local network that share a document now
@MainActor
@Observable
final class SharingBrowser {
    struct Found: Identifiable, Hashable {
        let endpoint: NWEndpoint
        let name: String
        var id: NWEndpoint { endpoint }
    }

    private(set) var found: [Found] = []
    private(set) var problem: String?
    @ObservationIgnored private var browser: NWBrowser?

    func start(isOnThisMacOnly: Bool = false) {
        guard browser == nil else { return }
        let browser = NWBrowser(for: .bonjour(type: SharingNetwork.bonjourType, domain: nil),
                                using: SharingNetwork.browserParameters(isOnThisMacOnly: isOnThisMacOnly))
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            MainActor.assumeIsolated {
                self?.found = results.compactMap {
                    guard case let .service(name, _, _, _) = $0.endpoint else { return nil }
                    return Found(endpoint: $0.endpoint, name: SharingNetwork.displayName(name))
                }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            }
        }
        browser.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case .ready: self?.problem = nil
                case .waiting, .failed: self?.problem = "macSVG cannot look for other Macs. It may not be allowed to use the local network."
                default: break
                }
            }
        }
        self.browser = browser
        browser.start(queue: .main)
    }

    func stop() {
        browser?.cancel()
        browser = nil
        found = []
    }
}
