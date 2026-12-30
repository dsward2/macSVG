//
//  SharingInternet.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import dnssd
import Foundation
import Network

// MARK: - Attempts

/// Keeps one address from trying again and again, or from using up all connections. Those who have joined are not counted.
struct SharingAttempts {
    static let largestNumber = 20
    /// Fewer for the internet, so that people nearby can always connect
    static let largestNumberFromInternet = 12
    static let largestNumberFromOneAddress = 5
    /// How many points block an address, and for how long after the last one
    static let limit = 10
    static let timeBlocked = 600.0

    enum Failure: Int {
        case wrongCode = 1
        /// The owner said no. After the third time, nobody is asked anymore.
        case declined = 4
    }

    private var points: [String: (count: Int, last: Date)] = [:]
    /// Connected, but the request has not come yet
    private var waiting: [String: Int] = [:]
    private var waitingFromInternet = 0

    /// Whether to accept a connection. If so, call `didEnd` later.
    mutating func begin(from host: NWEndpoint.Host?, at now: Date = .now) -> Bool {
        let address = Self.address(host), isFromInternet = SharingAddress.isPublic(host)
        guard !isBlocked(address, at: now), waiting.values.reduce(0, +) < Self.largestNumber,
              waiting[address, default: 0] < Self.largestNumberFromOneAddress,
              !isFromInternet || waitingFromInternet < Self.largestNumberFromInternet else { return false }
        waiting[address, default: 0] += 1
        if isFromInternet { waitingFromInternet += 1 }
        return true
    }

    mutating func didEnd(from host: NWEndpoint.Host?) {
        let address = Self.address(host)
        guard let count = waiting[address] else { return }
        waiting[address] = count > 1 ? count - 1 : nil
        if SharingAddress.isPublic(host) { waitingFromInternet -= 1 }
    }

    mutating func didFail(_ failure: Failure, from host: NWEndpoint.Host?, at now: Date = .now) {
        points = points.filter { now.timeIntervalSince($0.value.last) < Self.timeBlocked }
        // Someone with very many addresses must not fill the memory
        if points.count >= 1000, let oldest = points.min(by: { $0.value.last < $1.value.last }) { points[oldest.key] = nil }
        let address = Self.address(host)
        points[address] = ((points[address]?.count ?? 0) + failure.rawValue, now)
    }

    private func isBlocked(_ address: String, at now: Date) -> Bool {
        guard let points = points[address] else { return false }
        return points.count >= Self.limit && now.timeIntervalSince(points.last) < Self.timeBlocked
    }

    /// One IPv6 network counts as one address, because each Mac in it has a great many.
    static func address(_ host: NWEndpoint.Host?) -> String {
        switch host {
        case let .ipv4(address): address.rawValue.map(String.init).joined(separator: ".")
        case let .ipv6(address):
            address.asIPv4.map { Self.address(.ipv4($0)) }
                ?? address.rawValue.prefix(8).map { String(format: "%02x", $0) }.joined()
        case let .name(name, _): name
        default: ""
        }
    }
}

enum SharingAddress {
    /// False for local networks, VPNs, and the shared addresses of internet providers. IPv6 only if it is certain.
    static func isPublic(_ host: NWEndpoint.Host?) -> Bool {
        switch host {
        case let .ipv4(address): isPublic(address)
        case let .ipv6(address): address.asIPv4.map(isPublic) ?? (address.rawValue[0] & 0xE0 == 0x20)
        default: false
        }
    }

    static func isPublic(_ address: IPv4Address) -> Bool {
        let bytes = Array(address.rawValue)
        switch (bytes[0], bytes[1]) {
        case (0, _), (10, _), (127, _), (100, 64...127), (169, 254), (172, 16...31), (192, 168), (198, 18...19), (224..., _): return false
        default: return true
        }
    }
}

// MARK: - Router

/// Asks the router to pass connections from the internet on to this Mac (UPnP or NAT-PMP). macOS does the work, and asks
/// again as long as this is active. It also ends when macSVG quits.
@MainActor
class RouterPort {
    enum State: Hashable {
        case asking
        /// The address for others. The port is nil if only the address was asked for.
        case open(address: String, port: UInt16?)
        case failed(String)
    }

    final var didChange: (State) -> Void = { _ in }
    /// Changed only on the main thread
    private nonisolated(unsafe) var service: DNSServiceRef?
    private var isAddressOnly = false
    private var hasAnswer = false

    init() {}

    deinit { if let service { DNSServiceRefDeallocate(service) } }

    /// Without a port, this only asks for the address, and opens nothing.
    func start(port: UInt16?) {
        stop()
        isAddressOnly = port == nil
        hasAnswer = false
        didChange(.asking)
        let number = (port ?? 0).bigEndian
        let error = DNSServiceNATPortMappingCreate(&service, 0, 0, port == nil ? 0 : DNSServiceProtocol(kDNSServiceProtocol_TCP),
                                                   number, number, 0, { _, _, _, error, address, _, _, port, _, context in
            guard let context else { return }
            MainActor.assumeIsolated {
                Unmanaged<RouterPort>.fromOpaque(context).takeUnretainedValue()
                    .didAnswer(error, address: UInt32(bigEndian: address), port: UInt16(bigEndian: port))
            }
        }, Unmanaged.passUnretained(self).toOpaque())
        guard error == kDNSServiceErr_NoError, let service else { return didChange(.failed(Self.noAnswer)) }
        DNSServiceSetDispatchQueue(service, .main)
        // It can still work later
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            MainActor.assumeIsolated {
                if let self, self.service == service, !self.hasAnswer { self.didChange(.failed(Self.noAnswer)) }
            }
        }
    }

    /// Closes the port.
    func stop() {
        if let service { DNSServiceRefDeallocate(service) }
        service = nil
    }

    private func didAnswer(_ error: DNSServiceErrorType, address: UInt32, port: UInt16) {
        hasAnswer = true
        didChange(Self.state(error, address: address, port: port, isAddressOnly: isAddressOnly))
    }

    static let noAnswer = "The router did not open a port. Its settings may have a switch for this, called UPnP or NAT-PMP. Or open a port in the router yourself."
    static let sharedAddress = "The router has no internet address of its own, so nobody can reach it from outside. Your internet provider may be able to change that. A VPN works too."

    static func state(_ error: DNSServiceErrorType, address: UInt32, port: UInt16, isAddressOnly: Bool) -> State {
        if Int(error) == kDNSServiceErr_DoubleNAT { return .failed(sharedAddress) }
        guard Int(error) == kDNSServiceErr_NoError, address != 0, isAddressOnly || port != 0 else { return .failed(noAnswer) }
        let bytes = withUnsafeBytes(of: address.bigEndian) { Data($0) }
        guard let found = IPv4Address(bytes), SharingAddress.isPublic(found) else { return .failed(sharedAddress) }
        return .open(address: bytes.map(String.init).joined(separator: "."), port: isAddressOnly ? nil : port)
    }
}

/// Stands in for a router, for developers: `-SharingTestRouter 203.0.113.5:4000`, or anything else for an error
final class TestRouterPort: RouterPort {
    private let answer: String

    init(_ answer: String) { self.answer = answer }

    override func start(port: UInt16?) {
        didChange(.asking)
        let parts = answer.split(separator: ":")
        guard parts.count == 2, let number = UInt16(parts[1]) else { return didChange(.failed(Self.noAnswer)) }
        didChange(.open(address: String(parts[0]), port: port == nil ? nil : number))
    }

    override func stop() {}
}
