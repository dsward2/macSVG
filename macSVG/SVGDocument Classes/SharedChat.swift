//
//  SharedChat.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import Foundation

/// Someone's line in the chat of a shared document, as one receiver gets it
struct ChatLine: Codable, Hashable, Sendable {
    var name: String
    /// An index in the list of colors, see `SharedPerson`
    var color: Int
    var text: String
    /// The receiver wrote it.
    var isOwn = false

    static let longestText = 2000

    /// Text comes from other people, and appears in windows. Nil if nothing is left.
    static func cleaned(_ text: String) -> String? {
        let allowed = text.prefix(longestText).unicodeScalars.filter { scalar in
            switch scalar.properties.generalCategory {
            case .control: scalar == "\n" || scalar == "\t"
            // The joiners and tags in emoji and in some languages may stay, but nothing that turns the text around
            case .format: !scalar.properties.isBidiControl
            case .surrogate, .unassigned, .privateUse: false
            default: true
            }
        }
        // One character can have any number of marks
        let result = String(String.UnicodeScalarView(allowed.prefix(longestText * 4))).trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }
}

// MARK: - Nothing gets lost

/// All items that the receiver has not confirmed yet, so a packet that is lost, late, or there twice does not matter
struct ReliablePacket<Item: Codable & Hashable & Sendable>: Codable, Hashable, Sendable {
    var items: [Item]
    /// The number of the last item. The first one of all has the number 1.
    var last: Int
    /// The last number that the sender of this packet has received
    var received: Int
}

/// One end of a connection that sends items in their order, each one once
struct ReliableEnd<Outgoing: Codable & Hashable & Sendable, Incoming: Codable & Hashable & Sendable> {
    private(set) var waiting: [Outgoing] = []
    private var last = 0
    private var received = 0
    private var needsToSend = false

    mutating func add(_ item: Outgoing, keeping count: Int) {
        waiting.append(item)
        if waiting.count > count { waiting.removeFirst(waiting.count - count) }
        last += 1
        needsToSend = true
    }

    /// Nil if there is nothing new
    mutating func packet() -> ReliablePacket<Outgoing>? {
        guard needsToSend else { return nil }
        needsToSend = false
        return ReliablePacket(items: waiting, last: last, received: received)
    }

    /// Sends again what is not confirmed yet.
    mutating func check() { if !waiting.isEmpty { needsToSend = true } }

    /// The new items, but not more than `limit`: the others come again.
    mutating func receive(_ packet: ReliablePacket<Incoming>, limit: Int = .max) -> [Incoming] {
        guard packet.last >= packet.items.count else { return [] }
        let confirmed = min(max(0, packet.received), last)
        waiting.removeFirst(max(0, waiting.count - (last - confirmed)))
        guard !packet.items.isEmpty else { return [] }
        needsToSend = true      // also if there is nothing new: the confirmation was lost then
        let new = packet.last > received ? packet.items.suffix(packet.last - received) : []
        let accepted = new.prefix(limit)
        if !accepted.isEmpty { received = packet.last - (new.count - accepted.count) }
        return Array(accepted)
    }
}

// MARK: - Chat

/// The chat of a shared document. It is not saved, and someone who joins gets only what is written from then on.
///
/// Call `flush()` about 20 times a second, and `check()` about once a second.
class SharedChat {
    struct Entry: Identifiable, Hashable {
        let id: Int
        let line: ChatLine
        /// When it came here. The clocks of the others can be wrong.
        let date: Date
    }

    static let largestCount = 500

    private(set) var entries: [Entry] = []
    /// Own texts that have not reached the one in charge yet
    var waiting: [String] { [] }
    /// The entry is new, or nil if only `waiting` has changed.
    var didChange: (Entry?) -> Void = { _ in }

    private var lastID = 0

    fileprivate func add(_ line: ChatLine) {
        lastID += 1
        let entry = Entry(id: lastID, line: line, date: Date())
        entries.append(entry)
        if entries.count > Self.largestCount { entries.removeFirst(entries.count - Self.largestCount) }
        didChange(entry)
    }

    /// Returns false if it is empty, or if too much is waiting already.
    @discardableResult
    func say(_ text: String) -> Bool { false }
    func flush() {}
    func check() {}
}

/// Puts the lines of everyone in one order.
final class SharedChatOwner: SharedChat {
    typealias Packet = ReliablePacket<ChatLine>

    var send: (SharingMessage, _ to: String) -> Void = { _, _ in }

    /// Nobody can write more than this in one second.
    static let linesPerCheck = 5

    private struct Member {
        var name: String
        var color: Int
        var end = ReliableEnd<ChatLine, String>()
        var allowance = SharedChatOwner.linesPerCheck
    }

    private let name: String
    private var members: [String: Member] = [:]

    init(name: String) { self.name = name }

    func add(_ id: String, name: String, color: Int) {
        members[id] = Member(name: SharingNetwork.displayName(name), color: color)
    }

    func remove(_ id: String) { members[id] = nil }

    override func say(_ text: String) -> Bool {
        guard let text = ChatLine.cleaned(text) else { return false }
        add(ChatLine(name: name, color: 0, text: text), from: nil)
        return true
    }

    private func add(_ line: ChatLine, from author: String?) {
        for id in members.keys {
            var line = line
            line.isOwn = id == author
            members[id]?.end.add(line, keeping: Self.largestCount)
        }
        var line = line
        line.isOwn = author == nil
        add(line)
    }

    func receive(_ message: SharingMessage, from id: String) {
        guard case let .say(packet) = message, var member = members[id] else { return }
        let texts = member.end.receive(packet, limit: member.allowance)
        member.allowance -= texts.count
        members[id] = member
        for text in texts {
            if let text = ChatLine.cleaned(text) { add(ChatLine(name: member.name, color: member.color, text: text), from: id) }
        }
    }

    override func flush() {
        for id in members.keys {
            if let packet = members[id]?.end.packet() { send(.chat(packet), id) }
        }
    }

    override func check() {
        for id in members.keys {
            members[id]?.allowance = Self.linesPerCheck
            members[id]?.end.check()
        }
        flush()
    }
}

final class SharedChatFollower: SharedChat {
    var send: (SharingMessage) -> Void = { _ in }

    static let largestNumberWaiting = 50

    private var end = ReliableEnd<String, ChatLine>()

    override var waiting: [String] { end.waiting }

    override func say(_ text: String) -> Bool {
        guard let text = ChatLine.cleaned(text), waiting.count < Self.largestNumberWaiting else { return false }
        end.add(text, keeping: Self.largestNumberWaiting)
        didChange(nil)
        return true
    }

    func receive(_ message: SharingMessage) {
        guard case let .chat(packet) = message else { return }
        let count = waiting.count
        // The own lines come back in this packet, and are not waiting anymore
        let lines = end.receive(packet)
        for var line in lines.suffix(Self.largestCount) {
            line.name = SharingNetwork.displayName(line.name)
            guard let text = ChatLine.cleaned(line.text) else { continue }
            line.text = text
            add(line)
        }
        if waiting.count != count { didChange(nil) }
    }

    override func flush() {
        if let packet = end.packet() { send(.say(packet)) }
    }

    override func check() {
        end.check()
        flush()
    }
}
