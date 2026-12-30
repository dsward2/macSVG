//
//  SharedChatTests.swift
//  macSVGTests
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import XCTest

final class SharedChatTests: XCTestCase {
    /// A network that delivers late, in another order, twice, or not at all
    private final class Network {
        let owner = SharedChatOwner(name: "Owner")
        var followers: [String: SharedChatFollower] = [:]
        var messages: [() -> Void] = []
        var isBad = false
        var random = SeededGenerator(seed: 1)

        init(_ names: String...) {
            owner.send = { [unowned self] message, id in post(message) { [unowned self] in followers[id]?.receive($0) } }
            for name in names { add(name) }
        }

        func add(_ name: String) {
            let follower = SharedChatFollower()
            follower.send = { [unowned self] message in post(message) { [unowned self] in owner.receive($0, from: name) } }
            followers[name] = follower
            owner.add(name, name: name, color: followers.count)
        }

        private func post(_ message: SharingMessage, _ deliver: @escaping (SharingMessage) -> Void) {
            let data = try! JSONEncoder().encode(message)
            let action = { deliver(try! JSONDecoder().decode(SharingMessage.self, from: data)) }
            if isBad && Int.random(in: 0..<3, using: &random) == 0 { return }
            messages.append(action)
            if isBad && Int.random(in: 0..<4, using: &random) == 0 { messages.append(action) }
        }

        func step() {
            owner.flush()
            for name in followers.keys.sorted() { followers[name]!.flush() }
            if isBad { messages.shuffle(using: &random) }
            let now = isBad ? messages.count / 2 : messages.count
            let batch = messages.prefix(now)
            messages.removeFirst(now)
            batch.forEach { $0() }
        }

        func settle() {
            isBad = false
            for _ in 0..<20 {
                owner.check()
                followers.values.forEach { $0.check() }
                for _ in 0..<4 { step() }
            }
        }
    }

    private struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64
        init(seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 }
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }

    private func texts(_ chat: SharedChat) -> [String] { chat.entries.map(\.line.text) }

    func testEveryoneGetsEveryLine() {
        let network = Network("Ann", "Bob"), ann = network.followers["Ann"]!, bob = network.followers["Bob"]!
        XCTAssertTrue(ann.say(" Hello\n"))
        XCTAssertFalse(ann.say(" \n "))
        XCTAssertEqual(ann.waiting, ["Hello"])
        XCTAssertEqual(ann.entries, [])
        network.step(); network.step()
        XCTAssertEqual(ann.waiting, [])
        network.owner.say("Hi")
        network.step()
        XCTAssertEqual(ann.entries.map(\.line), [ChatLine(name: "Ann", color: 1, text: "Hello", isOwn: true), ChatLine(name: "Owner", color: 0, text: "Hi")])
        XCTAssertEqual(bob.entries.map(\.line), [ChatLine(name: "Ann", color: 1, text: "Hello"), ChatLine(name: "Owner", color: 0, text: "Hi")])
        XCTAssertEqual(network.owner.entries.map(\.line.isOwn), [false, true])
    }

    func testNothingIsSentWithoutNews() {
        let network = Network("Ann")
        network.followers["Ann"]!.say("Hello")
        network.settle()
        network.owner.check()
        network.followers["Ann"]!.check()
        XCTAssertEqual(network.messages.count, 0)
    }

    func testBadNetwork() {
        for seed in 1...200 {
            let network = Network("Ann", "Bob", "Cat")
            network.random = SeededGenerator(seed: UInt64(seed))
            network.isBad = true
            var said: [String: [String]] = [:]
            for turn in 0..<120 {
                let who = ["Owner", "Ann", "Bob", "Cat"].randomElement(using: &network.random)!, text = "\(who) \(turn)"
                if turn % 6 == 0, network.followers[who]?.say(text) ?? network.owner.say(text) { said[who, default: []].append(text) }
                network.step()
                if turn % 20 == 19 { network.owner.check(); network.followers.values.forEach { $0.check() } }
            }
            network.settle()
            for (who, texts) in said { XCTAssertEqual(self.texts(network.owner).filter { $0.hasPrefix(who) }, texts, "seed \(seed)") }
            for follower in network.followers.values {
                XCTAssertEqual(texts(follower), texts(network.owner), "seed \(seed)")
                XCTAssertEqual(follower.waiting, [], "seed \(seed)")
            }
        }
    }

    func testJoinLaterAndLeave() {
        let network = Network("Ann")
        network.owner.say("Only for Ann")
        network.step()
        network.add("Bob")
        network.owner.say("For both")
        network.step()
        XCTAssertEqual(texts(network.followers["Bob"]!), ["For both"])
        XCTAssertEqual(texts(network.followers["Ann"]!), ["Only for Ann", "For both"])
        network.owner.remove("Ann")
        network.followers["Ann"]!.say("Not anymore")
        network.settle()
        XCTAssertEqual(texts(network.owner), ["Only for Ann", "For both"])
    }

    /// Someone who sends without end does not stop the others, and all of it still comes in the end.
    func testTooManyLines() {
        let network = Network("Ann", "Bob"), ann = network.followers["Ann"]!
        let accepted = (0..<80).filter { ann.say("\($0)") }.count
        XCTAssertEqual(accepted, SharedChatFollower.largestNumberWaiting)
        network.step()
        XCTAssertEqual(network.owner.entries.count, SharedChatOwner.linesPerCheck)
        network.followers["Bob"]!.say("Bob")
        network.step()
        XCTAssertEqual(texts(network.owner).last, "Bob")
        network.settle()
        XCTAssertEqual(texts(network.owner).filter { $0 != "Bob" }, (0..<accepted).map(String.init))
        XCTAssertEqual(texts(network.followers["Bob"]!), texts(network.owner))
    }

    func testOldLinesAreForgotten() {
        let network = Network("Ann")
        for number in 0..<700 { network.owner.say("\(number)") }
        network.settle()
        XCTAssertEqual(texts(network.owner), (200..<700).map(String.init))
        XCTAssertEqual(texts(network.followers["Ann"]!), (200..<700).map(String.init))
        network.owner.say("next")
        network.settle()
        XCTAssertEqual(texts(network.followers["Ann"]!).suffix(2), ["699", "next"])
    }

    func testCleanedText() {
        XCTAssertEqual(ChatLine.cleaned("a\u{202E}b\u{0}\u{1B}c\r\nd\te"), "abc\nd\te")
        XCTAssertEqual(ChatLine.cleaned("👩‍👩‍👧 é 日本"), "👩‍👩‍👧 é 日本")
        XCTAssertNil(ChatLine.cleaned("\u{202E}\n "))
        XCTAssertEqual(ChatLine.cleaned(String(repeating: "x", count: 9000))?.count, ChatLine.longestText)
        XCTAssertLessThanOrEqual(ChatLine.cleaned("a" + String(repeating: "\u{301}", count: 90_000))!.unicodeScalars.count, ChatLine.longestText * 4)
    }

    /// Any numbers can come from someone else.
    func testWrongPackets() {
        let network = Network("Ann"), ann = network.followers["Ann"]!
        for last in [Int.min, -1, 0, 1, Int.max] {
            for received in [Int.min, -1, 0, 1, Int.max] {
                for items in [[], ["x"], ["x", "y"]] {
                    network.owner.receive(.say(ReliablePacket(items: items, last: last, received: received)), from: "Ann")
                    network.owner.receive(.say(ReliablePacket(items: items, last: last, received: received)), from: "nobody")
                    ann.receive(.chat(ReliablePacket(items: items.map { ChatLine(name: "\u{202E}", color: -7, text: $0) }, last: last, received: received)))
                    network.owner.say("a")
                    ann.say("b")
                }
            }
        }
        XCTAssertTrue(ann.entries.allSatisfy { $0.line.name == "Someone" || $0.line.name == "Owner" })
    }
}
